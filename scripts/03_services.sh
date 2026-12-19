#!/bin/bash
# DNS, HTTPS and FTPS, all inside the services namespace.
. "$(dirname "$0")/common.sh"

# One internal certificate authority signs both servers, so clients can really check them.
mkdir -p "$RUN/tls"; cd "$RUN/tls"
openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/O=ALMASSAR/CN=ALMASSAR lab CA" \
    -keyout ca.key -out ca.crt 2>/dev/null
for name in www ftp; do
    openssl req -newkey rsa:2048 -nodes -subj "/O=ALMASSAR/CN=$name.almassar.local" \
        -keyout "$name.key" -out "$name.csr" 2>/dev/null
    openssl x509 -req -in "$name.csr" -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 \
        -extfile <(echo "subjectAltName=DNS:$name.almassar.local") -out "$name.crt" 2>/dev/null
done
chmod 600 ./*.key

# AppArmor only lets named read /etc/bind and write its pid file in /run/named.
ZONES=/etc/bind/almassar
install -d -o bind -g bind /run/named
mkdir -p "$ZONES"; cp "$CONF"/named.conf "$CONF"/db.* "$ZONES/"
named-checkconf "$ZONES/named.conf"
named-checkzone -q almassar.local "$ZONES/db.almassar.local"
in_ns services named -4 -u bind -c "$ZONES/named.conf"

in_ns services nginx -t -q -c "$CONF/nginx.conf"
in_ns services nginx -c "$CONF/nginx.conf"

# One account per department, locked in its own folder, with a random password.
install -m 600 /dev/null "$RUN/ftp-passwords"
for d in $DEPARTMENTS; do
    mkdir -p "/srv/almassar/$d/files"
    id "ftp_$d" &>/dev/null || useradd -M -d "/srv/almassar/$d" -s /usr/sbin/nologin "ftp_$d"
    password=$(openssl rand -hex 12)
    echo "ftp_$d:$password" | chpasswd
    echo "ftp_$d:$password" >> "$RUN/ftp-passwords"
    echo "Folder of $d" > "/srv/almassar/$d/files/welcome.txt"
    chown -R "ftp_$d:" "/srv/almassar/$d/files"
    chmod 700 "/srv/almassar/$d/files"
done
mkdir -p /var/run/vsftpd/empty
echo "auth required pam_unix.so
account required pam_unix.so" > /etc/pam.d/almassar-ftp
# vsftpd wants its file owned by root.
install -o root -m 600 "$CONF/vsftpd.conf" "$RUN/vsftpd.conf"
in_ns services vsftpd "$RUN/vsftpd.conf" < /dev/null > "$RUN/vsftpd-start.log" 2>&1 &
sleep 1
kill -0 $! || { echo "vsftpd did not start"; exit 1; }
echo $! > "$RUN/vsftpd.pid"
echo "services ready"
