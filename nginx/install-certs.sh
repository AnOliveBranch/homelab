#!/bin/bash
# Install SSL certificates using certbot with Cloudflare DNS plugin
sudo certbot certonly --agree-tos -m contact@anolivebranch.dev --dns-cloudflare --dns-cloudflare-credentials /etc/letsencrypt/cloudflare.ini --dns-cloudflare-propagation-seconds 30 -i nginx -d "*.anolivebranch.dev" -d "*.home.anolivebranch.dev"

# Test renewal process
sudo certbot renew --dry-run

echo "SSL certificate installation complete."
echo "Run ./update-nginx.sh to complete installation."