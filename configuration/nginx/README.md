# Nginx configuration

To set up nginx on a new server, run `chmod +x setup-nginx.sh && ./setup-nginx.sh` from this directory. It will set up the files, install nginx, then prompt to run the certbot installation. Run `./setup-certbot.sh` next. Then run `./install-certs.sh` to get the wildcard certs. Finally, run `./update-nginx.sh` to apply all changes.

To update nginx configuration on an existing server, run `./update-nginx.sh`. This will update all of the configuration files and hosts, as well as upgrade nginx to the latest version. It removes `.conf` files from `/etc/nginx/conf.d/hosts/` if they are not in the repository's `hosts/` directory, including manually created files. Other files are left untouched. If the configuration test fails, the running configuration remains active, but the copied and removed files are not rolled back.

To add an internal host, copy `template-internal.conf` to `hosts/`, replace the
placeholders, and deploy. Shared server and location directives belong in
`include/default.conf` and `include/proxy.conf`; do not copy the maps into
individual host files.
