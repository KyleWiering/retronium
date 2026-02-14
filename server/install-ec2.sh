#!/bin/bash
set -e

# Retronium EC2 Installation Script
# For Ubuntu 22.04 LTS on ARM64 (Graviton)

echo "=========================================="
echo "Retronium Server Installation"
echo "=========================================="

# Update system
echo "Updating system packages..."
sudo apt-get update
sudo apt-get upgrade -y

# Install required packages
echo "Installing dependencies..."
sudo apt-get install -y nginx certbot python3-certbot-nginx ufw

# Create retronium user
echo "Creating retronium user..."
if ! id -u retronium > /dev/null 2>&1; then
    sudo useradd -r -s /bin/false -d /opt/retronium retronium
fi

# Create directories
echo "Creating directories..."
sudo mkdir -p /opt/retronium
sudo mkdir -p /var/log/retronium

# Set permissions
sudo chown -R retronium:retronium /opt/retronium
sudo chown -R retronium:retronium /var/log/retronium

# Configure firewall
echo "Configuring firewall..."
sudo ufw --force enable
sudo ufw allow 22/tcp    # SSH
sudo ufw allow 80/tcp    # HTTP
sudo ufw allow 443/tcp   # HTTPS
sudo ufw reload

# Create systemd service
echo "Creating systemd service..."
cat <<EOF | sudo tee /etc/systemd/system/retronium.service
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

# Security
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ReadWritePaths=/var/log/retronium

[Install]
WantedBy=multi-user.target
EOF

# Configure Nginx
echo "Configuring Nginx..."
cat <<'EOF' | sudo tee /etc/nginx/sites-available/retronium
server {
    listen 80;
    server_name retronium.waryway.com;

    # Redirect to HTTPS
    return 301 https://$server_name$request_uri;
}

server {
    listen 443 ssl http2;
    server_name retronium.waryway.com;

    # SSL certificates (will be configured by certbot)
    ssl_certificate /etc/letsencrypt/live/retronium.waryway.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/retronium.waryway.com/privkey.pem;

    # SSL configuration
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_prefer_server_ciphers on;
    ssl_ciphers ECDHE-RSA-AES256-GCM-SHA512:DHE-RSA-AES256-GCM-SHA512:ECDHE-RSA-AES256-GCM-SHA384:DHE-RSA-AES256-GCM-SHA384;

    # Security headers
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-XSS-Protection "1; mode=block" always;

    # API and WebSocket proxy
    location /retronium/api/ {
        proxy_pass http://127.0.0.1:9000/retronium/api/;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 300s;
        proxy_connect_timeout 75s;
    }

    # Serve static files (if needed)
    location / {
        root /var/www/retronium;
        index index.html;
        try_files $uri $uri/ /index.html;
    }
}
EOF

# Enable site
sudo ln -sf /etc/nginx/sites-available/retronium /etc/nginx/sites-enabled/
sudo rm -f /etc/nginx/sites-enabled/default

# Test Nginx config
sudo nginx -t

# Reload systemd
sudo systemctl daemon-reload

echo ""
echo "=========================================="
echo "Installation Complete!"
echo "=========================================="
echo ""
echo "Next steps:"
echo "1. Deploy the binary to /opt/retronium/retronium"
echo "2. Set up SSL certificate:"
echo "   sudo certbot --nginx -d retronium.waryway.com"
echo "3. Start the service:"
echo "   sudo systemctl enable retronium"
echo "   sudo systemctl start retronium"
echo "4. Check status:"
echo "   sudo systemctl status retronium"
echo "   sudo journalctl -u retronium -f"
echo ""

