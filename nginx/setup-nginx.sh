# Install dependencies for Nginx repository setup
sudo apt update
sudo apt install -y curl gnupg2 ca-certificates lsb-release debian-archive-keyring
# Add Nginx signing key
curl https://nginx.org/keys/nginx_signing.key | gpg --dearmor \
    | sudo tee /usr/share/keyrings/nginx-archive-keyring.gpg >/dev/null
# Verify the imported key
mkdir /root/.gnupg
gpg --dry-run --quiet --no-keyring --import --import-options import-show /usr/share/keyrings/nginx-archive-keyring.gpg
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

# Set up and run certbot installation
sudo chmod +x setup-certbot.sh && sudo ./setup-certbot.sh

# Install our custom Nginx configuration
sudo cp -r include /etc/nginx/conf.d/ && sudo cp -r hosts/*.conf /etc/nginx/conf.d/

# Reload Nginx to apply changes
sudo nginx -t && sudo nginx -s reload