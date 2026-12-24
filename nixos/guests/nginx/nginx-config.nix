pkgs:

pkgs.runCommand "nginx-homelab-config" { } ''
  mkdir -p "$out"
  cp -R ${../../../configuration/nginx}/. "$out/"
  chmod -R u+w "$out"
  find "$out" -type f -name '*.conf' | while IFS= read -r file; do
    sed -i \
      -e "s|/etc/nginx/conf.d|$out|g" \
      -e "s|/etc/letsencrypt/live/anolivebranch.dev|/var/lib/acme/anolivebranch.dev|g" \
      -e "s|/var/lib/acme/anolivebranch.dev/privkey.pem|/var/lib/acme/anolivebranch.dev/key.pem|g" \
      -e "s|/data/logs|/var/log/nginx|g" \
      -e "s|/data/nginx/custom|/var/lib/nginx/custom|g" \
      "$file"
  done
''
