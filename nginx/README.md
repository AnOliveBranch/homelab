# Nginx configuration

Run `./update-nginx.sh` from this directory. It copies `http.conf` to
`/etc/nginx/conf.d/00-proxy-http.conf`, copies the includes and host files,
then tests and reloads Nginx. The main Nginx configuration must include
`/etc/nginx/conf.d/*.conf` inside its `http` block. Load `http.conf` only once,
before the host files: its maps and log formats are HTTP-level directives.

To add an internal host, copy `template-internal.conf` to `hosts/`, replace the
placeholders, and deploy. Shared server and location directives belong in
`include/default.conf` and `include/proxy.conf`; do not copy the maps into
individual host files.

Before deploying:

- Configure an Nginx `resolver` in the HTTP context using a DNS server reachable
  by Nginx that resolves the upstream hostnames. Variable-based `proxy_pass`
  needs an Nginx resolver even when system DNS is configured.
- The forwarded-protocol maps accept client-supplied headers; ensure an upstream
  proxy overwrites them if applications rely on those headers for security.
- HTTPS upstream certificate verification is not enabled in `proxy.conf`.
  Configure verification and a trusted CA if upstream authentication is needed.

`nginx-ext.conf` and `ns0.conf` are older examples, not deployed by
`update-nginx.sh`. They reference an ACME include absent from this repository
and a separate `npm-2` certificate; reconcile those paths before using them.
`setup-certbot.sh` overwrites `/etc/letsencrypt/cloudflare.ini` with a
placeholder, so do not rerun it without backing up existing credentials.
