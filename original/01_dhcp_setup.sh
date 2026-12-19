#!/bin/bash
# ===========================================================
# SCRIPT 01 - DHCP Server
# ===========================================================
# What is DHCP?
#   DHCP = Dynamic Host Configuration Protocol
#   When a new device connects to the network, instead of
#   manually setting an IP, DHCP gives it one automatically.
#
# What this script does:
#   - Installs the DHCP server software
#   - Writes a config file that defines IP pools per department
#   - Starts the DHCP server
# ===========================================================

echo "==== Setting up DHCP Server ===="

# ------------------------------------------------------------
# PART 1: Install DHCP server
# isc-dhcp-server is the standard DHCP server on Linux
# ------------------------------------------------------------
apt-get install -y isc-dhcp-server

echo "-> DHCP software installed"

# ------------------------------------------------------------
# PART 2: Write the DHCP configuration file
# This file tells the DHCP server:
#   - Which subnets it manages
#   - What IP range to hand out in each subnet
#   - What gateway and DNS to give each device
# ------------------------------------------------------------

cat > /etc/dhcp/dhcpd.conf << 'EOF'
# How long (seconds) a device keeps its IP before asking again
default-lease-time 600;
max-lease-time 7200;

# This server is the official DHCP server for these networks
authoritative;

# Tell all devices to use our DNS server and domain name
option domain-name-servers 172.17.0.2;
option domain-name "almassar.local";

# --- Purchases Department ---
# Network: 172.17.1.0/24
# Devices will get IPs between .10 and .50
subnet 172.17.1.0 netmask 255.255.255.0 {
    range 172.17.1.10 172.17.1.50;
    option routers 172.17.1.1;
}

# --- Clients Department ---
# Network: 172.17.4.0/24
subnet 172.17.4.0 netmask 255.255.255.0 {
    range 172.17.4.10 172.17.4.50;
    option routers 172.17.4.1;
}

# --- Human Resources Department ---
# Network: 172.17.6.0/24
subnet 172.17.6.0 netmask 255.255.255.0 {
    range 172.17.6.10 172.17.6.50;
    option routers 172.17.6.1;
}

# --- Services / Backbone ---
# Network: 172.17.0.0/24
subnet 172.17.0.0 netmask 255.255.255.0 {
    range 172.17.0.10 172.17.0.50;
    option routers 172.17.0.1;
}
EOF

echo "-> DHCP config file written"

# ------------------------------------------------------------
# PART 3: Tell DHCP which network interface to listen on
# We tell it to listen on ALL interfaces for simplicity
# ------------------------------------------------------------

# The file /etc/default/isc-dhcp-server sets the interface
# We set it to empty so it listens on all
sed -i 's/INTERFACESv4=.*/INTERFACESv4=""/' /etc/default/isc-dhcp-server

echo "-> DHCP interface configured"

# ------------------------------------------------------------
# PART 4: Start the DHCP server
# ------------------------------------------------------------
systemctl restart isc-dhcp-server
systemctl enable isc-dhcp-server   # auto-start on boot

# Check if it started successfully
if systemctl is-active --quiet isc-dhcp-server; then
    echo "-> DHCP server is running OK"
else
    echo "-> WARNING: DHCP server failed to start"
    echo "   Check logs with: journalctl -u isc-dhcp-server"
fi

echo ""
echo "==== DHCP Setup Complete ===="
echo ""
echo "  Department   | IP Pool"
echo "  -------------|----------------------------"
echo "  Purchases    | 172.17.1.10 to 172.17.1.50"
echo "  Clients      | 172.17.4.10 to 172.17.4.50"
echo "  HR           | 172.17.6.10 to 172.17.6.50"
echo ""
echo "  Quick test:"
echo "  systemctl status isc-dhcp-server"
echo ""
