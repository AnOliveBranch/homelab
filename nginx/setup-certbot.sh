#!/bin/bash

# Install snap
sudo apt install -y snapd

# Install certbot
sudo snap install --classic certbot
# Create symbolic link for certbot
sudo ln -s /snap/bin/certbot /usr/local/bin/certbot
# Set certbot to trust plugin with root privileges
sudo snap set certbot trust-plugin-with-root=ok
# Install cloudflare plugin for certbot
sudo snap install certbot-dns-cloudflare
# Set up cloudflare credentials
sudo mkdir -p /etc/letsencrypt
sudo tee /etc/letsencrypt/cloudflare.ini <<EOF
dns_cloudflare_api_token = YOUR_CLOUDFLARE_API_TOKEN
EOF
sudo chmod 600 /etc/letsencrypt/cloudflare.ini
echo "Cloudflare credentials setup required! Please replace YOUR_CLOUDFLARE_API_TOKEN with your actual Cloudflare API token in /etc/letsencrypt/cloudflare.ini"
echo "After setting up the Cloudflare credentials, you can use certbot with the cloudflare plugin to obtain SSL certificates."
echo "Run certbot with the cloudflare plugin using the following command:"
echo "certbot certonly --dns-cloudflare --dns-cloudflare-credentials /etc/letsencrypt/cloudflare.ini --dns-cloudflare-propagation-seconds 60 -i nginx -d anolivebranch.dev -d home.anolivebranch.dev"
echo "After installation, verify renewal with sudo certbot renew --dry-run"
echo "Then reload Nginx to apply the new certificates."
echo "sudo nginx -t && sudo nginx -s reload"
