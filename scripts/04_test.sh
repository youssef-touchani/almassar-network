#!/bin/bash
# Tests real behaviour from inside the departments. A running process is not enough to pass.
. "$(dirname "$0")/common.sh"
set +e
pass=0; fail=0
check() {   # check "description" command...
    local text=$1; shift
    if "$@" > /dev/null 2>&1; then echo "PASS $text"; pass=$((pass+1)); else echo "FAIL $text"; fail=$((fail+1)); fi
}
refused() { ! "$@"; }
# A refusal must have the right reason. Otherwise a stopped server would pass these tests.
# curl codes: 28 timeout, 35 TLS refused, 60 unknown certificate, 67 login denied, 9 folder denied
curl_error() { local want=$1; shift; "$@"; [ $? -eq "$want" ]; }
CA="$RUN/tls/ca.crt"
pw() { grep "^ftp_$1:" "$RUN/ftp-passwords" | cut -d: -f2; }
# The password goes through a config on stdin, so it does not show in the process list.
ftps() { local ns=$1 user=$2; shift 2; printf 'user = "ftp_%s:%s"\n' "$user" "$(pw "$user")" | in_ns "$ns" curl -sS -m 8 --ssl-reqd --cacert "$CA" -K - "$@"; }
address() { in_ns "$1" ip -4 -o addr show "$1-in" | awk '{print $4}' | cut -d/ -f1; }
resolves() { [ "$(in_ns "$1" dig +short +time=2 +tries=1 "$2")" = "$3" ]; }
lists_only() { [ "$(ftps "$1" "$1" ftp://ftp.almassar.local/files/ --list-only | tr -d '\r\n')" = "welcome.txt" ]; }

echo "## Addresses"
for d in $DEPARTMENTS; do
    prefix=${GW[$d]%.*}
    check "$d received an address from DHCP" grep -qE "^${prefix//./\\.}\.(1[0-9]|[2-4][0-9]|50)$" <(address "$d")
    check "$d reaches its gateway" in_ns "$d" ping -c1 -W2 "${GW[$d]}"
done

echo "## DNS"
for d in $DEPARTMENTS; do check "$d resolves www.almassar.local" resolves "$d" www.almassar.local "$SERVER"; done
check "reverse lookup works" [ "$(in_ns hr dig +short -x $SERVER)" = "ns1.almassar.local." ]
check "unknown internal name is not invented" [ -z "$(in_ns hr dig +short nothing.almassar.local)" ]
check "zone transfer refused" grep -q "Transfer failed" <(in_ns hr dig axfr almassar.local)

echo "## HTTPS"
for d in $DEPARTMENTS; do check "$d opens the portal, certificate checked" in_ns "$d" curl -fsS -m 5 --cacert "$CA" https://www.almassar.local; done
check "without our CA the certificate is refused" curl_error 60 in_ns hr curl -fsS -m 5 https://www.almassar.local
check "HTTP redirects to HTTPS" [ "$(in_ns hr curl -s -m 5 -o /dev/null -w '%{http_code}' http://www.almassar.local)" = 301 ]
check "TLS 1.1 refused" curl_error 35 in_ns hr curl -fsS -m 5 --cacert "$CA" --tls-max 1.1 https://www.almassar.local

echo "## FTPS"
echo "upload test" > "$RUN/upload.txt"
for d in $DEPARTMENTS; do
    check "$d sees only its own folder" lists_only "$d"
    check "$d uploads a file" ftps "$d" "$d" ftp://ftp.almassar.local/files/up.txt -T "$RUN/upload.txt"
    check "$d downloads the same file" cmp "$RUN/upload.txt" <(ftps "$d" "$d" ftp://ftp.almassar.local/files/up.txt)
    ftps "$d" "$d" ftp://ftp.almassar.local/files/ -Q "DELE files/up.txt" > /dev/null 2>&1
done
check "login without encryption refused" curl_error 67 in_ns hr curl -sS -m 5 -u "ftp_hr:$(pw hr)" ftp://ftp.almassar.local/
check "wrong password refused" curl_error 67 in_ns hr curl -sS -m 8 --ssl-reqd --cacert "$CA" -u ftp_hr:wrong ftp://ftp.almassar.local/
check "hr cannot leave its folder" curl_error 9 ftps hr hr "ftp://ftp.almassar.local/%2e%2e/purchases/files/" --path-as-is --list-only

echo "## Separation between departments"
# A small web server in HR stands for an internal machine nobody else should reach.
mkdir -p "$RUN/www-hr"
in_ns hr python3 -m http.server 8080 --directory "$RUN/www-hr" > /dev/null 2>&1 & web=$!
sleep 1
HR_IP=$(address hr)
check "HR reaches its own server" in_ns hr curl -fsS -m 3 "http://$HR_IP:8080"
check "purchases can ping HR" in_ns purchases ping -c1 -W2 "$HR_IP"
check "purchases cannot open the HR server" curl_error 28 in_ns purchases curl -fsS -m 3 "http://$HR_IP:8080"
check "clients cannot open the HR server" curl_error 28 in_ns clients curl -fsS -m 3 "http://$HR_IP:8080"
kill $web

echo "## Internet through NAT"
# HTTPS instead of ping, because some networks and cloud machines block ping.
web() { in_ns "$1" curl -fsS -m 10 -o /dev/null https://example.com; }
for d in $DEPARTMENTS; do check "$d opens an external site by name" web "$d"; done
in_ns backbone ip link set wan-bb down
check "cutting the uplink cuts the Internet" refused web hr
in_ns backbone ip link set wan-bb up; in_ns backbone ip route replace default via 10.200.0.1
check "it works again after reconnecting" web hr

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
