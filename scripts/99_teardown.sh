#!/bin/bash
# Removes what the lab created and nothing else. Safe to run twice.
. "$(dirname "$0")/common.sh"
set +e
for ns in $DEPARTMENTS services backbone; do
    ip netns pids "$ns" 2>/dev/null | xargs -r kill 2>/dev/null
done
sleep 1
for ns in $DEPARTMENTS services backbone; do ip netns del "$ns" 2>/dev/null; rm -rf "/etc/netns/$ns"; done
ip link del wan-host 2>/dev/null
while iptables -D FORWARD -j ALMASSAR 2>/dev/null; do :; done
iptables -F ALMASSAR 2>/dev/null; iptables -X ALMASSAR 2>/dev/null
while iptables -t nat -D POSTROUTING -j ALMASSAR 2>/dev/null; do :; done
iptables -t nat -F ALMASSAR 2>/dev/null; iptables -t nat -X ALMASSAR 2>/dev/null
for d in $DEPARTMENTS; do userdel "ftp_$d" 2>/dev/null; done
rm -rf "$RUN" /srv/almassar /etc/pam.d/almassar-ftp /etc/bind/almassar /etc/dhcp/almassar.conf
rm -f /var/lib/dhcp/dhcpd.leases-almassar* /run/dhcp-server/dhcpd.pid
for d in $DEPARTMENTS; do rm -f "/var/lib/dhcp/dhclient-$d.leases" "/run/dhclient-$d.pid"; done
echo "lab removed"
