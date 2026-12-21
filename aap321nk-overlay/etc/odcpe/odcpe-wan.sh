#!/bin/sh
# AAP321NK 5G WAN — ODU "ODCPE Lock" daemon. Keeps the ODU lock granted, then brings
# up the PPPoE WAN (netifd). RE'd from Nokia ndk lockmgr; schema proven 2026-06-12.
# Identity comes from the unit's own flash (see /etc/odcpe/odcpe.conf and README),
# never from this image. Started by /etc/init.d/odcpe-wan (procd).
. /etc/odcpe/odcpe-lib.sh
odcpe_load
odcpe_configured || { logger -t odcpe-wan "no identity configured - not touching the WAN"; exit 0; }

WD="$ODCPE_WANDEV"; VID="$ODCPE_VLAN"; CTRL="${WD}.${VID}"
ODU="$ODCPE_ODU"; SN="$ODCPE_SN"; HOST="$ODCPE_HOST"
EP="https://$ODU/open_service_function_web_app.cgi"
log(){ logger -t odcpe-wan "$*"; }

report(){  # $1=id ; corrected schema: version:1 + service AssistedDevice + real MACs + RemoteID
  local id="$1" ip phymac ctrlmac
  ip=$(ip -4 -o addr show "$CTRL" 2>/dev/null | awk '{print $4}' | cut -d/ -f1)
  phymac=$(cat /sys/class/net/"$WD"/address 2>/dev/null)
  ctrlmac=$(cat /sys/class/net/"$CTRL"/address 2>/dev/null)
  printf '{"version":1,"id":%s,"interface":"Nokia.GenericService","service":"AssistedDevice","function":"AssistedDeviceStatusReport","paralist":[{"SN":"%s","HostName":"%s","MACAddressList":["%s","%s"],"MgntMACAddress":"%s","MgntIP":"%s","RemoteID":""}]}' \
    "$id" "$SN" "$HOST" "$phymac" "$ctrlmac" "$ctrlmac" "${ip:-192.168.0.165}"
}

log "starting (wandev=$WD ctrl=$CTRL odu=$ODU sn=$SN user=$ODCPE_PPP_USER)"
id=0; busy=0; granted=0
while true; do
  # ensure the control plane has an ODU lease + a host route to the ODU
  if ! ip -4 addr show "$CTRL" 2>/dev/null | grep -q '192\.168\.0\.'; then
    ifup wanctrl >/dev/null 2>&1; sleep 3
  fi
  ip route replace "$ODU" dev "$CTRL" 2>/dev/null
  # ODCPE lock report
  R=$(curl -sk -m8 -X POST "$EP" -H 'Content-Type: application/json' -d "$(report "$id")" 2>/dev/null | tr -d '\n')
  if echo "$R" | grep -q '"result":0'; then
    [ "$granted" = 1 ] || log "ODU lock GRANTED (result:0)"
    granted=1; busy=0
  elif echo "$R" | grep -q 'Device is busy'; then
    busy=$((busy+1)); [ $busy -ge 3 ] && granted=1
  elif echo "$R" | grep -q 'not ready'; then
    : # ODU still booting
  else
    log "ODCPE[$id] -> ${R:-<no resp / :443 down>}"
  fi
  # Once granted, bring PPPoE up ONCE and let netifd own retries + keepalive.
  # Only ifup when wan is truly down (not "up", not "pending"/mid-dial) — re-ifup'ing
  # while netifd is retrying PADO tears the session every cycle (the flap bug).
  if [ "$granted" = 1 ]; then
    wst=$(ifstatus wan 2>/dev/null)
    if ! echo "$wst" | grep -q '"up": true' && ! echo "$wst" | grep -q '"pending": true'; then
      log "lock ok -> ifup wan (PPPoE)"
      ifup wan >/dev/null 2>&1
    fi
  fi
  id=$((id+1)); sleep 20
done
