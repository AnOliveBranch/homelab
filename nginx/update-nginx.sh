#!/bin/bash

# Update Nginx to the latest version from the repository
sudo apt update
sudo apt install -y nginx

# Update custom Nginx configuration files
sudo cp -r include /etc/nginx/conf.d/ && sudo cp -r hosts/*.conf /etc/nginx/conf.d/

# Reload Nginx to apply any changes
sudo nginx -t && sudo nginx -s reload