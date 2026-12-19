#!/bin/bash
# ===========================================================
# SCRIPT 03 - NAT (Network Address Translation)
# ===========================================================
# What is NAT?
#   Our departments use PRIVATE IPs (172.17.x.x)
#   The internet only understands PUBLIC IPs
#   NAT = translates private -> public when going to internet
#
#   Example:
#     Purchases (172.17.1.2) wants to visit google.com
#     NAT changes the source IP to the VM's public IP
#     Google replies to the VM's public IP
#     NAT forwards the reply back to 172.17.1.2
#
# What this script does:
#   - Finds your VM's internet-facing network interface
#   - Adds a MASQUERADE rule (the NAT rule)
#   - Allows traffic to flow between namespaces and internet
# ===========================================================

echo "==== Setting up NAT ===="

# ------------------------------------------------------------
# PART 1: Find the network interface that connects to internet
# "ip route" shows routing table
# The line starting with "default" shows which interface
# goes to the internet — we extract the interface name
# ------------------------------------------------------------

HOST_IFACE=$(ip route | grep '^default' | awk '{print $5}' | head -1)
echo "-> Detected internet interface: $HOST_IFACE"

# Safety check — if we couldn't find it, stop
if [ -z "$HOST_IFACE" ]; then
    echo "ERROR: Could not find internet interface!"
    echo "Run 'ip route' and look for the 'default' line"
    echo "Then set HOST_IFACE manually in this script"
    exit 1
fi

# ------------------------------------------------------------
# PART 2: Enable IP forwarding
# By default, Linux does NOT forward packets between interfaces
# We must enable this so backbone can route between departments
# net.ipv4.ip_forward=1 means: YES, forward packets
# ------------------------------------------------------------

sysctl -w net.ipv4.ip_forward=1
echo "-> IP forwarding enabled"

# Make it permanent (survives reboot)
grep -q "net.ipv4.ip_forward=1" /etc/sysctl.conf || \
    echo "net.ipv4.ip_forward=1" >> /etc/sysctl.conf

# ------------------------------------------------------------
# PART 3: Clear any old iptables rules
# We start fresh to avoid duplicate rules
# ------------------------------------------------------------

iptables -t nat -F    # flush NAT table
iptables -t nat -X    # delete custom chains in NAT table
echo "-> Old NAT rules cleared"

# ------------------------------------------------------------
# PART 4: Add the MASQUERADE rule (this IS the NAT)
# -t nat          = work in the NAT table
# -A POSTROUTING  = apply this rule AFTER routing decision
# -s 172.17.0.0/16 = source is any of our internal IPs
# -o $HOST_IFACE  = going OUT through the internet interface
# -j MASQUERADE   = hide the source IP behind the host's IP
# ------------------------------------------------------------

iptables -t nat -A POSTROUTING -s 172.17.0.0/16 -o $HOST_IFACE -j MASQUERADE
echo "-> NAT masquerade rule added"

# ------------------------------------------------------------
# PART 5: Allow forwarding of packets
# Without these rules, the FORWARD chain would block traffic
# ------------------------------------------------------------

# Allow packets from our internal network to go anywhere
iptables -A FORWARD -s 172.17.0.0/16 -j ACCEPT

# Allow replies to come back to our internal network
iptables -A FORWARD -d 172.17.0.0/16 -m state --state RELATED,ESTABLISHED -j ACCEPT

echo "-> Forwarding rules added"

# ------------------------------------------------------------
# PART 6: Port forwarding — so external users can reach services
# DNAT = Destination NAT = change the destination IP
# When someone connects to port 443 on our host, send them
# to 172.17.0.2:443 (our HTTPS server in services namespace)
# ------------------------------------------------------------

# HTTPS (port 443) -> services namespace web server
iptables -t nat -A PREROUTING -p tcp --dport 443 \
    -j DNAT --to-destination 172.17.0.2:443

# FTP (port 21) -> services namespace FTP server
iptables -t nat -A PREROUTING -p tcp --dport 21 \
    -j DNAT --to-destination 172.17.0.2:21

echo "-> Port forwarding rules added (443 and 21)"

# ------------------------------------------------------------
# PART 7: Save rules so they survive reboot
# ------------------------------------------------------------
apt-get install -y iptables-persistent 2>/dev/null
iptables-save > /etc/iptables/rules.v4 2>/dev/null || true
echo "-> NAT rules saved"

echo ""
echo "==== NAT Setup Complete ===="
echo ""
echo "  Internet interface : $HOST_IFACE"
echo "  Internal network   : 172.17.0.0/16"
echo "  Port 443 forwarded to 172.17.0.2 (HTTPS)"
echo "  Port 21  forwarded to 172.17.0.2 (FTPS)"
echo ""
echo "  Quick test:"
echo "  ip netns exec purchases ping -c2 8.8.8.8"
echo ""
