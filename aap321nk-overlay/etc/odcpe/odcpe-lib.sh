#!/bin/sh
# Shared loader for the odcpe scripts. SOURCE it, then call odcpe_load:
#     . /etc/odcpe/odcpe-lib.sh ; odcpe_load
# It sets the ODCPE_* variables in the caller's shell (image defaults first, then
# the unit's identity — see /etc/odcpe/odcpe.conf for why the identity is never
# part of an image).

ODCPE_DEFAULTS=/etc/odcpe/odcpe.conf
ODCPE_CFG_MNT=/mnt/cfg

odcpe_unset_identity() {
	ODCPE_SN= ODCPE_WAN_MAC= ODCPE_CTRL_MAC= ODCPE_PPP_USER= ODCPE_PPP_PASS=
}

odcpe_mtd_by_name() {   # $1 = partition name -> its mtd number on stdout
	awk -F'"' -v n="$1" '$2 == n {sub("mtd","",$1); sub(":.*","",$1); print $1; exit}' /proc/mtd
}

odcpe_source_from_cfg() {   # source $ODCPE_CFG_MNT/odcpe.conf, attaching the cfg volume if needed
	local m d own=0 rc=1
	[ -f "$ODCPE_CFG_MNT/odcpe.conf" ] && { . "$ODCPE_CFG_MNT/odcpe.conf"; return 0; }
	grep -q " $ODCPE_CFG_MNT " /proc/mounts && return 1	# mounted, but no identity there
	m=$(odcpe_mtd_by_name cfg); [ -n "$m" ] || return 1
	d=$(ubiattach -m "$m" 2>/dev/null | sed -n 's/.*UBI device number \([0-9]*\).*/\1/p')
	if [ -z "$d" ]; then		# already attached? reuse it
		for u in /sys/class/ubi/ubi[0-9]*; do
			[ -r "$u/mtd_num" ] && [ "$(cat "$u/mtd_num")" = "$m" ] && d=${u##*/ubi}
		done
	else
		own=1
	fi
	[ -n "$d" ] || return 1
	mkdir -p "$ODCPE_CFG_MNT"
	if mount -t ubifs "ubi${d}:cfg" "$ODCPE_CFG_MNT" 2>/dev/null ||
	   mount -t ubifs "ubi${d}_0" "$ODCPE_CFG_MNT" 2>/dev/null; then
		[ -f "$ODCPE_CFG_MNT/odcpe.conf" ] && { . "$ODCPE_CFG_MNT/odcpe.conf"; rc=0; }
		umount "$ODCPE_CFG_MNT"
	fi
	[ "$own" = 1 ] && ubidetach -d "$d" 2>/dev/null
	return $rc
}

odcpe_load() {
	# Identity fields come from the identity file ONLY: clear them first so a file
	# that omits a key cannot inherit a value from another file (or a caller's env).
	odcpe_unset_identity
	[ -f "$ODCPE_DEFAULTS" ] && . "$ODCPE_DEFAULTS"
	if [ -n "${ODCPE_IDENTITY_FILE:-}" ]; then
		[ -f "$ODCPE_IDENTITY_FILE" ] && . "$ODCPE_IDENTITY_FILE"
	elif odcpe_source_from_cfg; then
		:
	elif [ -f /etc/odcpe/odcpe.local.conf ]; then
		. /etc/odcpe/odcpe.local.conf
	fi
	ODCPE_WANDEV=${ODCPE_WANDEV:-wan}
	ODCPE_VLAN=${ODCPE_VLAN:-1999}
	ODCPE_ODU=${ODCPE_ODU:-192.168.0.1}
	ODCPE_HOST=${ODCPE_HOST:-AAP321NK}
	ODCPE_MTU=${ODCPE_MTU:-1492}
}

odcpe_configured() {   # 0 = enabled and a complete identity is present
	[ "${ODCPE_ENABLED:-0}" = 1 ] || return 1
	[ -n "${ODCPE_PPP_USER:-}" ] && [ -n "${ODCPE_PPP_PASS:-}" ] && [ -n "${ODCPE_SN:-}" ]
}
