#!/bin/bash
# ===========================================================
# SCRIPT 02 - DNS Server
# ===========================================================
# What is DNS?
#   DNS = Domain Name System
#   Instead of typing 172.17.0.2 in the browser,
#   you can type www.almassar.local — DNS translates it.
#   It's like a phonebook: name -> IP address.
#
# What this script does:
#   - Installs BIND9 (the DNS server software)
#   - Creates the zone "almassar.local"
#   - Maps names like www, ftp, ns1 to their IPs
#   - Forwards unknown names (like google.com) to 8.8.8.8
# ===========================================================

echo "==== Setting up DNS Server (BIND9) ===="

# ------------------------------------------------------------
# PART 1: Install BIND9
# bind9 = the DNS server
# bind9utils = extra tools to check config files
# ------------------------------------------------------------
apt-get install -y bind9 bind9utils dnsutils

echo "-> BIND9 installed"

# Create a folder to store our zone files
mkdir -p /etc/bind/zones

# ------------------------------------------------------------
# PART 2: Configure BIND9 options
# This file controls general DNS server behavior
# ------------------------------------------------------------

cat > /etc/bind/named.conf.options << 'EOF'
options {
    directory "/var/cache/bind";

    # Only accept DNS queries from our internal network
    allow-query { localhost; 172.17.0.0/16; };

    # If we don't know a name, ask Google's DNS (8.8.8.8)
    forwarders { 8.8.8.8; 8.8.4.4; };
    forward only;

    # Listen on localhost and our services IP
    listen-on { 127.0.0.1; 172.17.0.2; };

    # Disable IPv6 listening
    listen-on-v6 { none; };

    dnssec-validation auto;
};
EOF

echo "-> DNS options configured"

# ------------------------------------------------------------
# PART 3: Declare our custom zone
# A zone = a domain we control (almassar.local)
# We also create a reverse zone (IP -> name lookup)
# ------------------------------------------------------------

cat > /etc/bind/named.conf.local << 'EOF'
# Forward zone: name -> IP
zone "almassar.local" {
    type master;
    file "/etc/bind/zones/db.almassar.local";
};

# Reverse zone: IP -> name (for 172.17.x.x addresses)
zone "17.172.in-addr.arpa" {
    type master;
    file "/etc/bind/zones/db.172.17";
};
EOF

echo "-> Zone declarations written"

# ------------------------------------------------------------
# PART 4: Create the forward zone file
# This is the actual "phonebook" — name to IP mappings
# ------------------------------------------------------------

cat > /etc/bind/zones/db.almassar.local << 'EOF'
; Zone file for almassar.local
; The semicolon (;) starts a comment in zone files

$TTL 604800   ; How long other DNS servers cache our answers (1 week)

; SOA = Start of Authority — identifies this as the master DNS
@   IN  SOA  ns1.almassar.local. admin.almassar.local. (
        2025010101  ; Serial number (update this when you change the file)
        604800      ; Refresh: how often slaves check for updates
        86400       ; Retry: how long to wait if refresh fails
        2419200     ; Expire: when to stop serving if master unreachable
        604800 )    ; Negative TTL: how long to cache "not found" answers

; NS record: who is the name server for this zone?
@   IN  NS   ns1.almassar.local.

; A records: hostname -> IP address
ns1     IN  A   172.17.0.2    ; DNS server itself
dhcp    IN  A   172.17.0.2    ; DHCP server
www     IN  A   172.17.0.2    ; Web server (HTTPS)
ftp     IN  A   172.17.0.2    ; FTP server (FTPS)

; Department gateways
gw-purchases  IN  A  172.17.1.1
gw-clients    IN  A  172.17.4.1
gw-hr         IN  A  172.17.6.1
EOF

echo "-> Forward zone file written"

# ------------------------------------------------------------
# PART 5: Create the reverse zone file
# Maps IPs back to names (used by some tools and logs)
# ------------------------------------------------------------

cat > /etc/bind/zones/db.172.17 << 'EOF'
; Reverse zone for 172.17.x.x

$TTL 604800
@   IN  SOA  ns1.almassar.local. admin.almassar.local. (
        2025010101 604800 86400 2419200 604800 )

@   IN  NS   ns1.almassar.local.

; PTR records: last two octets reversed -> hostname
; 172.17.0.2 -> 2.0 -> ns1.almassar.local
2.0     IN  PTR  ns1.almassar.local.
2.0     IN  PTR  www.almassar.local.
2.0     IN  PTR  ftp.almassar.local.
1.1     IN  PTR  gw-purchases.almassar.local.
1.4     IN  PTR  gw-clients.almassar.local.
1.6     IN  PTR  gw-hr.almassar.local.
EOF

echo "-> Reverse zone file written"

# ------------------------------------------------------------
# PART 6: Set correct file permissions for BIND9
# ------------------------------------------------------------
chown -R bind:bind /etc/bind/zones
chmod 644 /etc/bind/zones/*

# ------------------------------------------------------------
# PART 7: Check the config before starting
# named-checkconf checks the main config
# named-checkzone checks the zone file syntax
# ------------------------------------------------------------
echo "-> Validating config files..."
named-checkconf && echo "   [OK] named.conf is valid"
named-checkzone almassar.local /etc/bind/zones/db.almassar.local && echo "   [OK] Zone file is valid"

# ------------------------------------------------------------
# PART 8: Start BIND9
# ------------------------------------------------------------
systemctl restart bind9
systemctl enable bind9

if systemctl is-active --quiet bind9; then
    echo "-> DNS server is running OK"
else
    echo "-> WARNING: DNS failed to start"
    echo "   Check: journalctl -u bind9"
fi

echo ""
echo "==== DNS Setup Complete ===="
echo ""
echo "  Domain  : almassar.local"
echo "  Server  : 172.17.0.2"
echo ""
echo "  Hostnames:"
echo "    www.almassar.local  -> 172.17.0.2"
echo "    ftp.almassar.local  -> 172.17.0.2"
echo "    ns1.almassar.local  -> 172.17.0.2"
echo ""
echo "  Quick test:"
echo "  dig @127.0.0.1 www.almassar.local"
echo "  dig @127.0.0.1 ftp.almassar.local"
echo ""
