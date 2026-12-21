#!/bin/sh
# Bake the AAP321NK 5G WAN (ODCPE lock + PPPoE) into the network config:
#  - wan device gets the matched IDU MAC (PPPoE source), if the identity names one
#  - a VLAN-1999 control device (mgmt MAC) + 'wanctrl' DHCP interface (no default/peerdns)
#  - 'wan' becomes proto pppoe, auto=0 (the odcpe-wan service dials it after the grant)
# netifd then owns PPPoE routing/DNS and the firewall 'wan' zone NATs LAN clients.
# Idempotent; safe to re-run (called from the uci-default and from the service start,
# so an identity installed AFTER first boot still gets applied).
. /etc/odcpe/odcpe-lib.sh
odcpe_load
odcpe_configured || { logger -t odcpe-wan "no identity configured - leaving the WAN as-is"; exit 0; }

WD="$ODCPE_WANDEV"; VID="$ODCPE_VLAN"; CTRL="${WD}.${VID}"

# WAN device MAC: only when the identity names one (otherwise keep 02_network's
# per-unit cfg MAC). Note: config_generate created it under the same name.
uci -q delete network.odcpe_wandev
uci set network.odcpe_wandev=device
uci set network.odcpe_wandev.name="$WD"
[ -n "${ODCPE_WAN_MAC:-}" ] && uci set network.odcpe_wandev.macaddr="$ODCPE_WAN_MAC"
uci -q delete network.wan.macaddr

# VLAN-1999 control device with the mgmt MAC
uci -q delete network.odcpe_ctrldev
uci set network.odcpe_ctrldev=device
uci set network.odcpe_ctrldev.type='8021q'
uci set network.odcpe_ctrldev.ifname="$WD"
uci set network.odcpe_ctrldev.vid="$VID"
uci set network.odcpe_ctrldev.name="$CTRL"
[ -n "${ODCPE_CTRL_MAC:-}" ] && uci set network.odcpe_ctrldev.macaddr="$ODCPE_CTRL_MAC"

# control plane: DHCP from the ODU, but NO default route and NO peer DNS
uci set network.wanctrl=interface
uci set network.wanctrl.device="$CTRL"
uci set network.wanctrl.proto='dhcp'
uci set network.wanctrl.defaultroute='0'
uci set network.wanctrl.peerdns='0'

# data plane: PPPoE on the wan device, but DON'T auto-dial — the odcpe-wan service
# brings it up (ifup wan) only after the ODU lock is granted.
uci set network.wan=interface
uci set network.wan.device="$WD"
uci set network.wan.proto='pppoe'
uci set network.wan.username="$ODCPE_PPP_USER"
uci set network.wan.password="$ODCPE_PPP_PASS"
uci set network.wan.ipv6='auto'
uci set network.wan.mtu="$ODCPE_MTU"
uci set network.wan.auto='0'

uci commit network
# At first boot netifd is not up yet (nothing to reload); when re-applied later,
# tell netifd about the new device/interfaces.
ubus -t 2 list network.interface >/dev/null 2>&1 && /etc/init.d/network reload >/dev/null 2>&1
exit 0
