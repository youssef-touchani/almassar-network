#!/bin/bash
# ===========================================================
# SCRIPT 07 - Teardown (Clean Reset)
# Removes everything so you can start fresh
# ===========================================================

echo "==== Tearing Down Network ===="

# Stop services
systemctl stop isc-dhcp-server vsftpd nginx bind9 2>/dev/null

# Remove veth interfaces (deleting one end removes both)
ip link del veth-pur-in 2>/dev/null
ip link del veth-cli-in 2>/dev/null
ip link del veth-hr-in  2>/dev/null
ip link del veth-svc-in 2>/dev/null

# Delete namespaces
for ns in purchases clients hr backbone services; do
    ip netns del $ns 2>/dev/null && echo "-> Removed namespace: $ns"
done

# Clear NAT rules
iptables -t nat -F
iptables -F FORWARD

echo ""
echo "==== Teardown complete. Run 00_setup_network.sh to start again. ===="
