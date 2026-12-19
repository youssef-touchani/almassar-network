#!/bin/bash
# Five namespaces connected to a backbone, and a link from the backbone to the host.
. "$(dirname "$0")/common.sh"
mkdir -p "$RUN"

for ns in $DEPARTMENTS services backbone; do
    ip netns add "$ns"
    in_ns "$ns" ip link set lo up
done

# cable <namespace> <gateway address on the backbone>
cable() {
    ip link add "$1-in" type veth peer name "$1-bb"
    ip link set "$1-in" netns "$1"
    ip link set "$1-bb" netns backbone
    in_ns "$1" ip link set "$1-in" up
    in_ns backbone ip addr add "$2/24" dev "$1-bb"
    in_ns backbone ip link set "$1-bb" up
}
for d in $DEPARTMENTS; do cable "$d" "${GW[$d]}"; done
cable services 172.17.0.1

# Servers keep a fixed address. Departments get theirs from DHCP.
in_ns services ip addr add "$SERVER/24" dev services-in
in_ns services ip route add default via 172.17.0.1

# Without this link the backbone has no way out, so NAT cannot work.
ip link add wan-host type veth peer name wan-bb
ip link set wan-bb netns backbone
ip addr add 10.200.0.1/30 dev wan-host
ip link set wan-host up
in_ns backbone ip addr add 10.200.0.2/30 dev wan-bb
in_ns backbone ip link set wan-bb up
in_ns backbone ip route add default via 10.200.0.1
ip route add 172.17.0.0/16 via 10.200.0.2
in_ns backbone sysctl -qw net.ipv4.ip_forward=1

# ip netns shows this file to the namespace instead of the host's resolv.conf.
for d in $DEPARTMENTS; do
    mkdir -p "/etc/netns/$d"
    printf 'nameserver %s\nsearch almassar.local\n' "$SERVER" > "/etc/netns/$d/resolv.conf"
done
echo "network ready"
