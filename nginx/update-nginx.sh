#!/bin/bash

set -e

# Update Nginx to the latest version from the repository
sudo apt update
sudo apt install -y nginx

# Update custom Nginx configuration files
sudo cp -r include /etc/nginx/conf.d/
sudo cp http.conf /etc/nginx/conf.d/00-proxy-http.conf
sudo cp hosts/*.conf /etc/nginx/conf.d/

# Reload Nginx to apply any changes
sudo nginx -t && sudo nginx -s reload