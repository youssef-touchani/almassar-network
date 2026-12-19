#!/bin/bash
# The DHCP server runs on the backbone, because it has one interface in each department.
. "$(dirname "$0")/common.sh"
# AppArmor only lets dhcpd and dhclient use these folders on Ubuntu.
mkdir -p /run/dhcp-server
cp "$CONF/dhcpd.conf" /etc/dhcp/almassar.conf
touch /var/lib/dhcp/dhcpd.leases-almassar
in_ns backbone dhcpd -q -4 -cf /etc/dhcp/almassar.conf -lf /var/lib/dhcp/dhcpd.leases-almassar \
    -pf /run/dhcp-server/dhcpd.pid \
    purchases-bb clients-bb hr-bb
for d in $DEPARTMENTS; do
    in_ns "$d" timeout 30 dhclient -q -1 -lf "/var/lib/dhcp/dhclient-$d.leases" -pf "/run/dhclient-$d.pid" "$d-in" 2>/dev/null
    echo "$d: $(in_ns "$d" ip -4 -br addr show "$d-in")"
done
