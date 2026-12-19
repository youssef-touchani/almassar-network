#!/bin/bash
# ===========================================================
# SCRIPT 05 - FTPS Secure File Transfer Server
# ===========================================================
# What is FTPS?
#   FTP  = File Transfer Protocol (sends files, but NOT encrypted)
#   FTPS = FTP + SSL/TLS encryption (secure version)
#
#   Users can upload/download files securely.
#   Each department gets its own user and folder.
#
# What this script does:
#   - Installs vsftpd (the FTP server software)
#   - Generates an SSL certificate for encryption
#   - Creates one FTP user per department
#   - Creates separate folders per department
#   - Configures vsftpd to use TLS (making it FTPS)
# ===========================================================

echo "==== Setting up FTPS Server ===="

# ------------------------------------------------------------
# PART 1: Install vsftpd and OpenSSL
# vsftpd = Very Secure FTP Daemon (the FTP server)
# ------------------------------------------------------------
apt-get install -y vsftpd openssl

echo "-> vsftpd installed"

# ------------------------------------------------------------
# PART 2: Create SSL certificate for FTPS
# Same idea as HTTPS — we need a certificate for encryption
# ------------------------------------------------------------

mkdir -p /etc/vsftpd/ssl

openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/vsftpd/ssl/vsftpd.key \
    -out    /etc/vsftpd/ssl/vsftpd.crt \
    -subj "/C=MA/ST=Rabat/L=Rabat/O=ALMASSAR/CN=ftp.almassar.local"

echo "-> FTPS SSL certificate generated"

# ------------------------------------------------------------
# PART 3: Create department FTP folders
# Each department gets its own folder
# /srv/ftp/almassar/ is the root
# ------------------------------------------------------------

mkdir -p /srv/ftp/almassar/purchases   # folder for purchases team
mkdir -p /srv/ftp/almassar/clients     # folder for clients team
mkdir -p /srv/ftp/almassar/hr          # folder for HR team

# Put a welcome file in each folder so we can test later
echo "Welcome - Purchases FTP folder" > /srv/ftp/almassar/purchases/welcome.txt
echo "Welcome - Clients FTP folder"   > /srv/ftp/almassar/clients/welcome.txt
echo "Welcome - HR FTP folder"        > /srv/ftp/almassar/hr/welcome.txt

echo "-> FTP folders created"

# ------------------------------------------------------------
# PART 4: Create one Linux user per department
# -M = don't create a home folder (we set it manually)
# -s /bin/false = they can't log in via SSH, only FTP
# ------------------------------------------------------------

# Delete users if they already exist (clean start)
userdel ftp_purchases 2>/dev/null
userdel ftp_clients   2>/dev/null
userdel ftp_hr        2>/dev/null

# Create users
useradd -M -s /bin/false ftp_purchases
useradd -M -s /bin/false ftp_clients
useradd -M -s /bin/false ftp_hr

# Set passwords
echo "ftp_purchases:COURSE_PASSWORD" | chpasswd
echo "ftp_clients:COURSE_PASSWORD"   | chpasswd
echo "ftp_hr:COURSE_PASSWORD"        | chpasswd

# Point each user to their department folder
usermod -d /srv/ftp/almassar/purchases ftp_purchases
usermod -d /srv/ftp/almassar/clients   ftp_clients
usermod -d /srv/ftp/almassar/hr        ftp_hr

# Give ownership of each folder to its user
chown -R ftp_purchases /srv/ftp/almassar/purchases
chown -R ftp_clients   /srv/ftp/almassar/clients
chown -R ftp_hr        /srv/ftp/almassar/hr

echo "-> FTP users created"

# ------------------------------------------------------------
# PART 5: Write vsftpd configuration
# This is the main config file that controls everything
# ------------------------------------------------------------

# Back up the original config first
cp /etc/vsftpd.conf /etc/vsftpd.conf.backup 2>/dev/null

cat > /etc/vsftpd.conf << 'EOF'
# ---- Basic settings ----
listen=YES                  # run vsftpd as a standalone server
listen_ipv6=NO              # don't use IPv6
anonymous_enable=NO         # no anonymous (guest) logins allowed
local_enable=YES            # allow local Linux users to login
write_enable=YES            # allow uploading files
local_umask=022             # default permissions for uploaded files

# ---- Logging ----
xferlog_enable=YES          # log all file transfers
xferlog_file=/var/log/vsftpd.log

# ---- Chroot jail ----
# Prevents users from going above their home folder
# ftp_purchases can only see /srv/ftp/almassar/purchases
chroot_local_user=YES
allow_writeable_chroot=YES

# ---- Passive mode (PASV) ----
# Passive mode = the client connects to the server (not vice versa)
# Required when server is behind NAT/firewall
pasv_enable=YES
pasv_min_port=40000         # passive ports range start
pasv_max_port=50000         # passive ports range end
pasv_address=172.17.0.2     # our server IP

# ---- SSL/TLS settings (this makes it FTPS) ----
ssl_enable=YES                      # turn on SSL
force_local_data_ssl=YES            # data transfer MUST be encrypted
force_local_logins_ssl=YES          # login MUST be encrypted
ssl_tlsv1=YES                       # allow TLS v1
ssl_sslv2=NO                        # disable old SSLv2
ssl_sslv3=NO                        # disable old SSLv3
require_ssl_reuse=NO                # some clients need this OFF

# Path to our SSL certificate and key
rsa_cert_file=/etc/vsftpd/ssl/vsftpd.crt
rsa_private_key_file=/etc/vsftpd/ssl/vsftpd.key
EOF

echo "-> vsftpd config written"

# ------------------------------------------------------------
# PART 6: Start vsftpd
# ------------------------------------------------------------
systemctl restart vsftpd
systemctl enable vsftpd

if systemctl is-active --quiet vsftpd; then
    echo "-> FTPS server is running OK"
else
    echo "-> WARNING: vsftpd failed to start"
    echo "   Check: journalctl -u vsftpd"
fi

echo ""
echo "==== FTPS Setup Complete ===="
echo ""
echo "  FTP Server  : ftp.almassar.local (172.17.0.2)"
echo "  Port        : 21 (with TLS encryption)"
echo ""
echo "  Users:"
echo "    ftp_purchases / COURSE_PASSWORD -> /srv/ftp/almassar/purchases"
echo "    ftp_clients   / COURSE_PASSWORD -> /srv/ftp/almassar/clients"
echo "    ftp_hr        / COURSE_PASSWORD -> /srv/ftp/almassar/hr"
echo ""
echo "  Quick test:"
echo "  curl --ssl-reqd -u ftp_purchases:COURSE_PASSWORD ftp://127.0.0.1/"
echo ""
