#!/bin/bash
# ===========================================================
# SCRIPT 04 - HTTPS Secure Web Server
# ===========================================================
# What is HTTPS?
#   HTTP  = normal web traffic (not encrypted, anyone can read it)
#   HTTPS = encrypted web traffic using SSL/TLS certificate
#
#   We use Nginx as the web server software.
#   We create a "self-signed" SSL certificate (free, for internal use).
#   Self-signed = we sign it ourselves instead of buying one.
#   Browsers will show a warning, but the connection IS encrypted.
#
# What this script does:
#   - Installs Nginx (web server) and OpenSSL (for certificates)
#   - Generates a self-signed SSL certificate
#   - Creates a simple internal web page for ALMASSAR
#   - Configures Nginx to serve it over HTTPS on port 443
#   - Redirects HTTP (port 80) to HTTPS (port 443)
# ===========================================================

echo "==== Setting up HTTPS Web Server ===="

# ------------------------------------------------------------
# PART 1: Install required software
# nginx   = the web server
# openssl = tool to create SSL certificates
# ------------------------------------------------------------
apt-get install -y nginx openssl

echo "-> Nginx and OpenSSL installed"

# ------------------------------------------------------------
# PART 2: Create folders we need
# ------------------------------------------------------------

mkdir -p /etc/nginx/ssl          # store SSL certificate files
mkdir -p /var/www/almassar       # store our web pages

# ------------------------------------------------------------
# PART 3: Generate a self-signed SSL certificate
#
# openssl req = create a certificate request
# -x509       = make it self-signed (not sent to a CA)
# -nodes      = no password on the private key
# -days 365   = valid for 1 year
# -newkey rsa:2048 = generate a new 2048-bit RSA key
# -keyout     = where to save the private key
# -out        = where to save the certificate
# -subj       = certificate details (country, org, domain)
# ------------------------------------------------------------

openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/nginx/ssl/almassar.key \
    -out    /etc/nginx/ssl/almassar.crt \
    -subj "/C=MA/ST=Rabat/L=Rabat/O=ALMASSAR/CN=www.almassar.local"

echo "-> SSL certificate generated"

# ------------------------------------------------------------
# PART 4: Create the internal web page (HTML)
# This is the page users see when they visit https://www.almassar.local
# ------------------------------------------------------------

cat > /var/www/almassar/index.html << 'EOF'
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <title>ALMASSAR - Internal Portal</title>
    <style>
        body { font-family: Arial; background: #1a1a2e; color: #eee; padding: 40px; }
        h1   { color: #e94560; }
        .box { background: #16213e; border: 1px solid #0f3460;
               padding: 20px; margin: 15px 0; border-radius: 8px; }
        .box h2 { color: #e94560; margin-top: 0; }
    </style>
</head>
<body>
    <h1>ALMASSAR Company - Internal Portal</h1>
    <p>Connection: <strong>HTTPS (Secure)</strong></p>

    <div class="box">
        <h2>Purchases Department</h2>
        <p>Network: 172.17.1.0/24 | Gateway: 172.17.1.1</p>
    </div>

    <div class="box">
        <h2>Clients Department</h2>
        <p>Network: 172.17.4.0/24 | Gateway: 172.17.4.1</p>
    </div>

    <div class="box">
        <h2>Human Resources Department</h2>
        <p>Network: 172.17.6.0/24 | Gateway: 172.17.6.1</p>
    </div>

    <div class="box">
        <h2>Network Services</h2>
        <p>DHCP | DNS | NAT | HTTPS | FTPS — all running on 172.17.0.2</p>
    </div>
</body>
</html>
EOF

echo "-> Web page created"

# ------------------------------------------------------------
# PART 5: Write the Nginx configuration
# This tells Nginx how to serve our site
# ------------------------------------------------------------

# First, remove the default site
rm -f /etc/nginx/sites-enabled/default

# Write our site config
cat > /etc/nginx/sites-available/almassar << 'EOF'
# Block 1: Redirect HTTP (port 80) to HTTPS (port 443)
# Anyone typing http:// gets sent to https:// automatically
server {
    listen 80;
    server_name www.almassar.local 172.17.0.2;
    return 301 https://$host$request_uri;
}

# Block 2: The actual HTTPS server
server {
    listen 443 ssl;
    server_name www.almassar.local 172.17.0.2;

    # Where to find our web pages
    root  /var/www/almassar;
    index index.html;

    # SSL certificate files we created above
    ssl_certificate     /etc/nginx/ssl/almassar.crt;
    ssl_certificate_key /etc/nginx/ssl/almassar.key;

    # Only use secure SSL/TLS versions
    ssl_protocols TLSv1.2 TLSv1.3;

    # Serve files normally
    location / {
        try_files $uri $uri/ =404;
    }
}
EOF

# Enable our site by creating a symlink
ln -sf /etc/nginx/sites-available/almassar /etc/nginx/sites-enabled/almassar

echo "-> Nginx config written"

# ------------------------------------------------------------
# PART 6: Test the config and start Nginx
# nginx -t = test config for syntax errors before starting
# ------------------------------------------------------------

echo "-> Testing Nginx config..."
nginx -t

systemctl restart nginx
systemctl enable nginx

if systemctl is-active --quiet nginx; then
    echo "-> Nginx is running OK"
else
    echo "-> WARNING: Nginx failed to start"
    echo "   Check: journalctl -u nginx"
fi

echo ""
echo "==== HTTPS Setup Complete ===="
echo ""
echo "  Web server  : https://172.17.0.2"
echo "  Domain      : https://www.almassar.local"
echo "  Certificate : /etc/nginx/ssl/almassar.crt"
echo ""
echo "  Quick test:"
echo "  curl -k https://127.0.0.1"
echo "  (open browser and go to https://172.17.0.2)"
echo ""
