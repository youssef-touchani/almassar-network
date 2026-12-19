#!/bin/bash
# ===========================================================
# SCRIPT 06 - Test Everything
# ===========================================================
# Runs simple checks on each service and prints PASS or FAIL
#
# Usage:
#   ./06_test_all.sh           → run all tests
#   ./06_test_all.sh 1         → run only Test 1 (Namespaces)
#   ./06_test_all.sh 6         → run only Test 6 (NAT)
#   ./06_test_all.sh 8         → run only Test 8 (FTPS)
# ===========================================================

RUN_ONLY=${1:-"all"}   # if argument given, run only that test number

echo "==== Running All Tests ===="
echo ""

PASS=0
FAIL=0

pass() { echo "  [PASS] $1"; ((PASS++)); }
fail() { echo "  [FAIL] $1"; ((FAIL++)); }

should_run() {
    [ "$RUN_ONLY" = "all" ] || [ "$RUN_ONLY" = "$1" ]
}

# ------------------------------------------------------------
# TEST 1: Check all namespaces exist
# ------------------------------------------------------------
if should_run 1; then
echo "--- Test 1: Network Namespaces ---"
for ns in purchases clients hr backbone services; do
    if ip netns list | grep -q "^$ns"; then
        pass "Namespace '$ns' exists"
    else
        fail "Namespace '$ns' is MISSING — run 00_setup_network.sh"
    fi
done
echo ""
fi

# ------------------------------------------------------------
# TEST 2: Check IP addresses
# ------------------------------------------------------------
if should_run 2; then
echo "--- Test 2: IP Addresses ---"

check_ip() {
    local ns=$1 iface=$2 ip=$3
    if ip netns exec $ns ip addr show $iface 2>/dev/null | grep -q $ip; then
        pass "$ns has IP $ip on $iface"
    else
        fail "$ns is MISSING IP $ip on $iface"
    fi
}

check_ip backbone  veth-pur-bb 172.17.1.1
check_ip backbone  veth-cli-bb 172.17.4.1
check_ip backbone  veth-hr-bb  172.17.6.1
check_ip backbone  veth-svc-bb 172.17.0.1
check_ip purchases veth-pur-in 172.17.1.2
check_ip clients   veth-cli-in 172.17.4.2
check_ip hr        veth-hr-in  172.17.6.2
check_ip services  veth-svc-in 172.17.0.2
echo ""
fi

# ------------------------------------------------------------
# TEST 3: Ping between namespaces
# ------------------------------------------------------------
if should_run 3; then
echo "--- Test 3: Network Connectivity ---"

ping_test() {
    local from=$1 to=$2 label=$3
    if ip netns exec $from ping -c1 -W2 $to &>/dev/null; then
        pass "$label"
    else
        fail "$label — no response"
    fi
}

ping_test purchases 172.17.1.1 "Purchases can ping backbone"
ping_test clients   172.17.4.1 "Clients can ping backbone"
ping_test hr        172.17.6.1 "HR can ping backbone"
ping_test purchases 172.17.4.1 "Purchases can reach Clients (inter-dept)"
ping_test purchases 172.17.6.1 "Purchases can reach HR (inter-dept)"
ping_test clients   172.17.6.1 "Clients can reach HR (inter-dept)"
echo ""
fi

# ------------------------------------------------------------
# TEST 4: DHCP
# ------------------------------------------------------------
if should_run 4; then
echo "--- Test 4: DHCP Server ---"

if ip netns exec backbone ps aux 2>/dev/null | grep -q "[d]hcpd"; then
    pass "DHCP server is running (in backbone namespace)"
else
    fail "DHCP server is NOT running"
fi

for subnet in "172.17.1.0" "172.17.4.0" "172.17.6.0"; do
    if grep -q $subnet /etc/dhcp/dhcpd.conf 2>/dev/null; then
        pass "DHCP config has subnet $subnet"
    else
        fail "DHCP config MISSING subnet $subnet"
    fi
done
echo ""
fi

# ------------------------------------------------------------
# TEST 5: DNS
# ------------------------------------------------------------
if should_run 5; then
echo "--- Test 5: DNS Server ---"

if systemctl is-active --quiet bind9; then
    pass "DNS server (bind9) is running"
else
    fail "DNS server is NOT running"
fi

for name in www ftp ns1; do
    if dig @127.0.0.1 $name.almassar.local +short 2>/dev/null | grep -q "172.17"; then
        pass "DNS resolves $name.almassar.local"
    else
        fail "DNS cannot resolve $name.almassar.local"
    fi
done
echo ""
fi

# ------------------------------------------------------------
# TEST 6: NAT  ← CORRIGÉ : teste un vrai ping depuis purchases
# ------------------------------------------------------------
if should_run 6; then
echo "--- Test 6: NAT ---"

# Sous-test 6a : IP forwarding activé
if sysctl net.ipv4.ip_forward | grep -q "= 1"; then
    pass "IP forwarding is ON"
else
    fail "IP forwarding is OFF — run: sysctl -w net.ipv4.ip_forward=1"
fi

# Sous-test 6b : règle MASQUERADE présente
if iptables -t nat -L POSTROUTING -n | grep -q "MASQUERADE"; then
    pass "NAT masquerade rule exists"
else
    fail "NAT masquerade rule is MISSING — run 03_nat_setup.sh"
fi

# Sous-test 6c : VRAI test — ping 8.8.8.8 depuis le namespace purchases
if ip netns list | grep -q "^purchases"; then
    echo "  [INFO] Testing real internet access from 'purchases' namespace..."
    if ip netns exec purchases ping -c 3 -W 4 8.8.8.8 &>/dev/null; then
        pass "NAT works — 'purchases' can reach internet (ping 8.8.8.8 OK)"
    else
        fail "NAT BROKEN — 'purchases' cannot reach 8.8.8.8 — check iptables FORWARD rules"
    fi
else
    fail "Namespace 'purchases' not found — cannot test real NAT"
fi

# Sous-test 6d : règles FORWARD présentes
if iptables -L FORWARD -n | grep -q "172.17.0.0/16"; then
    pass "FORWARD rules for 172.17.0.0/16 exist"
else
    fail "FORWARD rules MISSING — traffic may be blocked"
fi
echo ""
fi

# ------------------------------------------------------------
# TEST 7: HTTPS
# ------------------------------------------------------------
if should_run 7; then
echo "--- Test 7: HTTPS Web Server ---"

if systemctl is-active --quiet nginx; then
    pass "Nginx is running"
else
    fail "Nginx is NOT running"
fi

if [ -f /etc/nginx/ssl/almassar.crt ]; then
    pass "SSL certificate file exists"
else
    fail "SSL certificate is MISSING"
fi

if curl -sk https://127.0.0.1 | grep -q "ALMASSAR"; then
    pass "HTTPS page loads correctly"
else
    fail "HTTPS page did not load"
fi
echo ""
fi

# ------------------------------------------------------------
# TEST 8: FTPS  ← CORRIGÉ : vraie connexion + upload/download
# ------------------------------------------------------------
if should_run 8; then
echo "--- Test 8: FTPS Server ---"

# Sous-test 8a : service vsftpd actif
if systemctl is-active --quiet vsftpd; then
    pass "vsftpd is running"
else
    fail "vsftpd is NOT running — run: systemctl start vsftpd"
fi

# Sous-test 8b : certificat SSL présent
if [ -f /etc/vsftpd/ssl/vsftpd.crt ]; then
    pass "FTPS SSL certificate exists"
else
    fail "FTPS SSL certificate MISSING"
fi

# Sous-test 8c : utilisateurs FTP présents
for user in ftp_purchases ftp_clients ftp_hr; do
    if id $user &>/dev/null; then
        pass "FTP user '$user' exists"
    else
        fail "FTP user '$user' MISSING"
    fi
done

# Sous-test 8d : VRAI test de connexion FTPS chiffrée (listing)
echo "  [INFO] Testing real FTPS encrypted connection..."
if curl --ssl-reqd -k \
        -u ftp_purchases:COURSE_PASSWORD \
        ftp://127.0.0.1/ \
        --list-only 2>/dev/null | grep -q "welcome.txt"; then
    pass "FTPS real connection OK (TLS login + directory listing)"
else
    fail "FTPS real connection FAILED — check vsftpd config or certificate"
fi

# Sous-test 8e : VRAI test upload
echo "  [INFO] Testing FTPS upload..."
TMPFILE=$(mktemp /tmp/ftps_test_XXXX.txt)
echo "test upload almassar" > "$TMPFILE"
if curl --ssl-reqd -k \
        -u ftp_purchases:COURSE_PASSWORD \
        ftp://127.0.0.1/ftps_upload_test.txt \
        -T "$TMPFILE" 2>/dev/null; then
    pass "FTPS upload OK"
    # Nettoyage du fichier uploadé
    curl --ssl-reqd -k \
         -u ftp_purchases:COURSE_PASSWORD \
         ftp://127.0.0.1/ \
         -Q "DELE ftps_upload_test.txt" &>/dev/null
else
    fail "FTPS upload FAILED"
fi
rm -f "$TMPFILE"

# Sous-test 8f : VRAI test download
echo "  [INFO] Testing FTPS download..."
if curl --ssl-reqd -k \
        -u ftp_purchases:COURSE_PASSWORD \
        ftp://127.0.0.1/welcome.txt \
        -o /dev/null 2>/dev/null; then
    pass "FTPS download OK (welcome.txt retrieved)"
else
    fail "FTPS download FAILED"
fi
echo ""
fi

# ------------------------------------------------------------
# SUMMARY
# ------------------------------------------------------------
echo "=============================="
echo "  RESULTS: $PASS passed, $FAIL failed"
echo "=============================="
if [ $FAIL -eq 0 ]; then
    echo "  All tests passed! Network is ready."
else
    echo "  Some tests failed. Check the output above."
fi
echo ""