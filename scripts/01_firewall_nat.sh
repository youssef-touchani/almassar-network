#!/bin/bash
# The backbone decides who can talk to whom. The host only does NAT.
. "$(dirname "$0")/common.sh"
fw() { in_ns backbone iptables "$@"; }

fw -P FORWARD DROP
fw -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
for d in $DEPARTMENTS; do
    i="$d-bb"
    fw -A FORWARD -i "$i" -o services-bb -d "$SERVER" -p udp --dport 53 -j ACCEPT
    fw -A FORWARD -i "$i" -o services-bb -d "$SERVER" -p tcp -m multiport --dports 53,80,443,21,40000:40050 -j ACCEPT
    fw -A FORWARD -i "$i" -o wan-bb -j ACCEPT
    # Departments may ping each other, nothing more.
    for other in $DEPARTMENTS; do
        [ "$d" = "$other" ] || fw -A FORWARD -i "$i" -o "$other-bb" -p icmp -j ACCEPT
    done
done
# The DNS server has to reach its forwarders.
fw -A FORWARD -i services-bb -o wan-bb -p udp --dport 53 -j ACCEPT
fw -A FORWARD -i services-bb -o wan-bb -p tcp --dport 53 -j ACCEPT

# The backbone itself only answers ping and DHCP.
fw -P INPUT DROP
fw -A INPUT -i lo -j ACCEPT
fw -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
fw -A INPUT -p icmp -j ACCEPT
fw -A INPUT -p udp --dport 67 -j ACCEPT

# Own chains, so that cleaning up never touches other rules on the machine.
OUT=$(ip route show default | awk '{print $5; exit}')
[ -n "$OUT" ] || { echo "No default route on the host."; exit 1; }
sysctl -qw net.ipv4.ip_forward=1
iptables -t nat -N ALMASSAR
iptables -t nat -A ALMASSAR -s 172.17.0.0/16 -o "$OUT" -j MASQUERADE
iptables -t nat -A POSTROUTING -j ALMASSAR
iptables -N ALMASSAR
iptables -A ALMASSAR -i wan-host -o "$OUT" -j ACCEPT
iptables -A ALMASSAR -i "$OUT" -o wan-host -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -I FORWARD -j ALMASSAR
echo "firewall and NAT ready (out: $OUT)"
