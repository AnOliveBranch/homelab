#!/bin/bash

set -e

# Update Nginx to the latest version from the repository
sudo apt update
sudo apt install -y nginx

# Update custom Nginx configuration files
sudo cp -r include /etc/nginx/conf.d/
sudo cp -r hosts /etc/nginx/conf.d/
sudo cp http.conf /etc/nginx/conf.d/00-proxy-http.conf

# Remove deployed host configs that are no longer in the repository.
shopt -s nullglob
for deployed in /etc/nginx/conf.d/hosts/*.conf; do
    if [[ ! -f "$deployed" && ! -L "$deployed" ]]; then
        echo "Not removing non-file host config: $deployed" >&2
        exit 1
    fi
    if [[ ! -f "hosts/${deployed##*/}" ]]; then
        echo "Removing obsolete host config: $deployed"
        sudo rm -- "$deployed"
    fi
done

for deployed in /etc/nginx/conf.d/hosts/external/*.conf; do
    if [[ ! -f "$deployed" && ! -L "$deployed" ]]; then
        echo "Not removing non-file host config: $deployed" >&2
        exit 1
    fi
    if [[ ! -f "hosts/external/${deployed##*/}" ]]; then
        echo "Removing obsolete host config: $deployed"
        sudo rm -- "$deployed"
    fi
done

for deployed in /etc/nginx/conf.d/hosts/internal/*.conf; do
    if [[ ! -f "$deployed" && ! -L "$deployed" ]]; then
        echo "Not removing non-file host config: $deployed" >&2
        exit 1
    fi
    if [[ ! -f "hosts/internal/${deployed##*/}" ]]; then
        echo "Removing obsolete host config: $deployed"
        sudo rm -- "$deployed"
    fi
done

# Reload Nginx to apply any changes
sudo nginx -t && sudo nginx -s reload