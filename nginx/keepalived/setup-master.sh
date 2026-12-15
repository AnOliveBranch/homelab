#!/bin/bash

# Install required packages
apt install -y keepalived
# Create a system user for running keepalived scripts
useradd -r -s /sbin/nologin keepalived_script

# Copy the master keepalived configuration to the appropriate location
cp keepalived-master.conf /etc/keepalived/keepalived.conf
# Copy the check script to the appropriate location
cp check_nginx.sh /etc/keepalived/check_nginx.sh
chmod +x /etc/keepalived/check_nginx.sh

echo "Keepalived configuration downloaded."
echo "Action required: Update [HOST IPv6 ADDRESS] in /etc/keepalived/keepalived.conf and configure password"
echo "Updating the interface from eth0 may be required"
echo "Then restart the keepalived service to apply the changes."