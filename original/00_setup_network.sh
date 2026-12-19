#!/bin/bash
# ===========================================================
# SCRIPT 00 - Build the Network
# ===========================================================
# What this script does:
#   - Creates 5 "virtual machines" called namespaces
#   - Connects them with virtual cables called veth pairs
#   - Gives each one an IP address
#   - Sets up routing so they can talk to each other
# ===========================================================

echo "==== Starting Network Setup ===="

# ------------------------------------------------------------
# PART 1: Install basic networking tools (if not installed)
# ------------------------------------------------------------
apt-get install -y iproute2 iputils-ping net-tools

# ------------------------------------------------------------
# PART 2: Create the 5 network namespaces
# A namespace = an isolated virtual network space
# Think of it like a separate computer on the network
# ------------------------------------------------------------

# Delete old ones first (in case we ran the script before)
ip netns del purchases 2>/dev/null
ip netns del clients   2>/dev/null
ip netns del hr        2>/dev/null
ip netns del backbone  2>/dev/null
ip netns del services  2>/dev/null

# Create fresh namespaces
ip netns add purchases   # Purchases Department  -> will use 172.17.1.0/24
ip netns add clients     # Clients Department    -> will use 172.17.4.0/24
ip netns add hr          # Human Resources       -> will use 172.17.6.0/24
ip netns add backbone    # Central backbone      -> connects everyone
ip netns add services    # Services server       -> DHCP, DNS, HTTPS, FTPS

echo "-> 5 namespaces created"

# ------------------------------------------------------------
# PART 3: Create virtual cables (veth pairs)
# A veth pair = two ends of a cable
# One end goes inside the department, other end into backbone
# ------------------------------------------------------------

# Cable between purchases and backbone
ip link add veth-pur-in type veth peer name veth-pur-bb
# Move each end into its namespace
ip link set veth-pur-in netns purchases   # inner end -> purchases
ip link set veth-pur-bb netns backbone    # outer end -> backbone

# Cable between clients and backbone
ip link add veth-cli-in type veth peer name veth-cli-bb
ip link set veth-cli-in netns clients
ip link set veth-cli-bb netns backbone

# Cable between hr and backbone
ip link add veth-hr-in type veth peer name veth-hr-bb
ip link set veth-hr-in netns hr
ip link set veth-hr-bb netns backbone

# Cable between services and backbone
ip link add veth-svc-in type veth peer name veth-svc-bb
ip link set veth-svc-in netns services
ip link set veth-svc-bb netns backbone

echo "-> Virtual cables created"

# ------------------------------------------------------------
# PART 4: Assign IP addresses
# Format: ip netns exec NAMESPACE  ip addr add IP/MASK dev INTERFACE
# ------------------------------------------------------------

# --- Backbone side (these are the GATEWAYS for each department) ---
ip netns exec backbone ip addr add 172.17.1.1/24 dev veth-pur-bb  # gateway for purchases
ip netns exec backbone ip addr add 172.17.4.1/24 dev veth-cli-bb  # gateway for clients
ip netns exec backbone ip addr add 172.17.6.1/24 dev veth-hr-bb   # gateway for hr
ip netns exec backbone ip addr add 172.17.0.1/24 dev veth-svc-bb  # gateway for services

# --- Department side (IP of each department's connection) ---
ip netns exec purchases ip addr add 172.17.1.2/24 dev veth-pur-in
ip netns exec clients   ip addr add 172.17.4.2/24 dev veth-cli-in
ip netns exec hr        ip addr add 172.17.6.2/24 dev veth-hr-in
ip netns exec services  ip addr add 172.17.0.2/24 dev veth-svc-in

echo "-> IP addresses assigned"

# ------------------------------------------------------------
# PART 5: Turn on all the interfaces (like plugging in the cable)
# ------------------------------------------------------------

ip netns exec backbone  ip link set veth-pur-bb up
ip netns exec backbone  ip link set veth-cli-bb up
ip netns exec backbone  ip link set veth-hr-bb  up
ip netns exec backbone  ip link set veth-svc-bb up

ip netns exec purchases ip link set veth-pur-in up
ip netns exec clients   ip link set veth-cli-in up
ip netns exec hr        ip link set veth-hr-in  up
ip netns exec services  ip link set veth-svc-in up

# Turn on loopback (localhost) in each namespace
ip netns exec purchases ip link set lo up
ip netns exec clients   ip link set lo up
ip netns exec hr        ip link set lo up
ip netns exec backbone  ip link set lo up
ip netns exec services  ip link set lo up

echo "-> All interfaces turned on"

# ------------------------------------------------------------
# PART 6: Add default routes
# This tells each department: "to reach anything, go through backbone"
# ------------------------------------------------------------

ip netns exec purchases ip route add default via 172.17.1.1  # go through backbone
ip netns exec clients   ip route add default via 172.17.4.1
ip netns exec hr        ip route add default via 172.17.6.1
ip netns exec services  ip route add default via 172.17.0.1

echo "-> Default routes added"

# ------------------------------------------------------------
# PART 7: Enable IP forwarding on backbone
# This allows the backbone to FORWARD packets between departments
# Without this, packets would arrive at backbone but go nowhere
# ------------------------------------------------------------

ip netns exec backbone sysctl -w net.ipv4.ip_forward=1

# Also enable on the host machine (needed for NAT later)
sysctl -w net.ipv4.ip_forward=1

echo "-> IP forwarding enabled"

# ------------------------------------------------------------
# DONE - Print summary
# ------------------------------------------------------------
echo ""
echo "==== Network Setup Complete ===="
echo ""
echo "  Namespace      | Network         | Gateway"
echo "  ---------------|-----------------|----------"
echo "  purchases      | 172.17.1.0/24   | 172.17.1.1"
echo "  clients        | 172.17.4.0/24   | 172.17.4.1"
echo "  hr             | 172.17.6.0/24   | 172.17.6.1"
echo "  services       | 172.17.0.0/24   | 172.17.0.1"
echo ""
echo "  Quick test:"
echo "  ip netns exec purchases ping -c2 172.17.1.1"
echo "  ip netns exec purchases ping -c2 172.17.4.1"
echo ""
