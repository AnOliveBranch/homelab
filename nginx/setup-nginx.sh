#!/bin/bash

set -euo pipefail

# File setups
mkdir -p /root/.gnupg
mkdir -p /usr/share/keyrings
sudo mkdir -p /data/logs
sudo mkdir -p /etc/nginx/conf.d
sudo chown -R www-data:www-data /data/logs
sudo chmod +x setup-certbot.sh
sudo chmod +x update-nginx.sh
sudo chmod +x install-certs.sh

# Setup custom Nginx configuration files
sudo cp -r include /etc/nginx/conf.d/
sudo cp -r hosts /etc/nginx/conf.d/
sudo cp http.conf /etc/nginx/conf.d/00-proxy-http.conf

# Install dependencies for Nginx repository setup
sudo apt update
sudo apt install -y curl gnupg2 ca-certificates lsb-release debian-archive-keyring

# Retrieve and verify Nginx signing key
tmp_key=$(mktemp)
trap 'rm -f -- "$tmp_key"' EXIT

 # Download and verify the Nginx signing key
curl --fail --silent --show-error https://nginx.org/keys/nginx_signing.key \
    | gpg --dearmor > "$tmp_key"
# Verify the downloaded key's fingerprint
gpg --dry-run --quiet --no-keyring --import \
    --import-options import-show "$tmp_key"
# Prompt user to confirm key verification
read -r -p "Verified all key fingerprints? Type yes to continue: " answer
if [[ "$answer" != "yes" ]]; then
    echo "Key verification not confirmed; stopping." >&2
    exit 1
fi
# Install the verified key to the system keyring
sudo -A install -m 0644 "$tmp_key" /usr/share/keyrings/nginx-archive-keyring.gpg

# Add Nginx repository to sources list
echo "deb [signed-by=/usr/share/keyrings/nginx-archive-keyring.gpg] \
https://nginx.org/packages/debian `lsb_release -cs` nginx" \
    | sudo tee /etc/apt/sources.list.d/nginx.list

# Set nginx repository priority
echo -e "Package: *\nPin: origin nginx.org\nPin: release o=nginx\nPin-Priority: 900\n" \
    | sudo tee /etc/apt/preferences.d/99nginx

# Update package lists
sudo apt update
# Install Nginx from the newly added repository
sudo apt install -y nginx

echo "Nginx installation complete. You can now run ./setup-certbot.sh to configure SSL certificates."