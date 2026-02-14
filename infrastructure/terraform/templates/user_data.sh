#!/bin/bash
set -e

# =============================================================================
# Retronium EC2 Initial Setup Script
# This script runs on first boot via cloud-init user_data
# =============================================================================

exec > /var/log/retronium-init.log 2>&1
echo "Starting Retronium initialization at $(date)"

# Update system packages
apt-get update
apt-get upgrade -y

# Install required packages
apt-get install -y nginx certbot python3-certbot-nginx ufw

# Create retronium user (if not exists)
if ! id -u retronium > /dev/null 2>&1; then
    useradd -r -s /bin/false -d /opt/retronium retronium
fi

# Create directories
mkdir -p /opt/retronium
mkdir -p /var/log/retronium
mkdir -p /var/www/retronium

# Set ownership
chown -R retronium:retronium /opt/retronium
chown -R retronium:retronium /var/log/retronium
chown -R www-data:www-data /var/www/retronium

# Configure firewall
ufw --force enable
ufw allow 22/tcp    # SSH
ufw allow 80/tcp    # HTTP
ufw allow 443/tcp   # HTTPS
ufw reload

# Create systemd service for retronium
cat > /etc/systemd/system/retronium.service << 'EOF'
[Unit]
Description=Retronium WebSocket Server
After=network.target

[Service]
Type=simple
User=retronium
Group=retronium
WorkingDirectory=/opt/retronium
ExecStart=/opt/retronium/retronium -port 9000
Restart=always
RestartSec=10
StandardOutput=append:/var/log/retronium/server.log
StandardError=append:/var/log/retronium/error.log

# Security settings
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/log/retronium

[Install]
WantedBy=multi-user.target
EOF

# Enable service (don't start yet - no binary)
systemctl daemon-reload
systemctl enable retronium

# Configure Nginx
cat > /etc/nginx/sites-available/retronium << 'NGINXCONF'
# HTTP -> HTTPS redirect
server {
    listen 80;
    server_name ${domain_name};

    # Allow Let's Encrypt ACME challenge
    location /.well-known/acme-challenge/ {
        root /var/www/certbot;
    }

    # Redirect all other traffic to HTTPS
    location / {
        return 301 https://$server_name$request_uri;
    }
}

# HTTPS server
server {
    listen 443 ssl http2;
    server_name ${domain_name};

    # SSL certificates (Let's Encrypt)
    ssl_certificate /etc/letsencrypt/live/${domain_name}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${domain_name}/privkey.pem;

    # SSL configuration
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_prefer_server_ciphers on;
    ssl_ciphers ECDHE-RSA-AES256-GCM-SHA512:DHE-RSA-AES256-GCM-SHA512:ECDHE-RSA-AES256-GCM-SHA384;
    ssl_session_cache shared:SSL:10m;
    ssl_session_timeout 1d;
    ssl_stapling on;
    ssl_stapling_verify on;

    # Security headers
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-XSS-Protection "1; mode=block" always;
    add_header Strict-Transport-Security "max-age=63072000" always;

    # Static files
    root /var/www/retronium;
    index index.html;

    # Main site
    location / {
        try_files $uri $uri/ /index.html;
    }

    # API proxy to backend
    location /retronium/api/ {
        proxy_pass http://127.0.0.1:9000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;

        # WebSocket support
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_read_timeout 86400;
        proxy_send_timeout 86400;
    }
}
NGINXCONF

# Enable site (remove default)
rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/retronium /etc/nginx/sites-enabled/

# Create temporary self-signed cert (until Let's Encrypt runs)
mkdir -p /etc/letsencrypt/live/${domain_name}
if [ ! -f /etc/letsencrypt/live/${domain_name}/fullchain.pem ]; then
    openssl req -x509 -nodes -days 1 -newkey rsa:2048 \
        -keyout /etc/letsencrypt/live/${domain_name}/privkey.pem \
        -out /etc/letsencrypt/live/${domain_name}/fullchain.pem \
        -subj "/CN=${domain_name}"
fi

# Test and reload nginx
nginx -t && systemctl reload nginx

# Create directory for ACME challenge
mkdir -p /var/www/certbot

# If domain is configured, attempt to get real SSL cert
%{ if domain_name != "" && email != "" ~}
# Wait for DNS propagation (may take a few minutes)
sleep 60

# Try to get Let's Encrypt certificate
certbot --nginx -d ${domain_name} --non-interactive --agree-tos --email ${email} --redirect || true
%{ endif ~}

# Create placeholder for static files
cat > /var/www/retronium/index.html << 'HTMLEOF'
<!DOCTYPE html>
<html>
<head>
    <title>Retronium - Deploying...</title>
</head>
<body>
    <h1>Retronium</h1>
    <p>Server is being configured. Static files will be deployed shortly.</p>
</body>
</html>
HTMLEOF

echo "Retronium initialization completed at $(date)"

