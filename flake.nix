{
  description = "Homelab NixOS guests";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      nginxConfig = import ./nixos/guests/nginx/nginx-config.nix pkgs;
      nginx = nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [ ./nixos/guests/nginx/configuration.nix ];
      };
      nginxVip = nginx.extendModules {
        modules = [ {
          homelab.nginx.vip = {
            enable = true;
            ipv6Source = "fd67:84d2:d793::1234";
          };
        } ];
      };
    in
    {
      nixosConfigurations.ct-nginx-nixos = nginx;

      packages.${system} = {
        nginx-lxc = nginx.config.system.build.tarball;
        nixos-rebuild = pkgs.nixos-rebuild;
        default = self.packages.${system}.nginx-lxc;
      };

      checks.${system} = {
        nginx = nginx.config.system.build.toplevel;
        nginx-config = pkgs.runCommand "nginx-homelab-config-check" {
          nativeBuildInputs = [ pkgs.openssl ];
        } ''
          set -eu
          mkdir -p "$TMPDIR/config" "$TMPDIR/certs" "$TMPDIR/logs" "$TMPDIR/custom"
          cp -R ${nginxConfig}/. "$TMPDIR/config/"
          chmod -R u+w "$TMPDIR/config"
          openssl req -x509 -newkey rsa:2048 -nodes -subj /CN=localhost -days 1 \
            -keyout "$TMPDIR/certs/key.pem" -out "$TMPDIR/certs/fullchain.pem" >/dev/null 2>&1
          find "$TMPDIR/config" -type f -name '*.conf' | while IFS= read -r file; do
            sed -i \
              -e "s|${nginxConfig}|$TMPDIR/config|g" \
              -e "s|/var/lib/acme/anolivebranch.dev|$TMPDIR/certs|g" \
              -e "s|/var/log/nginx|$TMPDIR/logs|g" \
              -e "s|/var/lib/nginx/custom|$TMPDIR/custom|g" \
              "$file"
          done
          cp ${nginx.config.environment.etc."nginx/nginx.conf".source} "$TMPDIR/nginx.conf"
          chmod u+w "$TMPDIR/nginx.conf"
          sed -i \
            -e "s|${nginxConfig}|$TMPDIR/config|g" \
            -e "s|/run/nginx/nginx.pid|$TMPDIR/nginx.pid|g" \
            -e "s|error_log /var/log/nginx/error.log|error_log stderr|g" \
            "$TMPDIR/nginx.conf"
          sed -i \
            -e 's/listen 80;/listen 18080;/g' \
            -e 's/listen \[::\]:80;/listen [::]:18080;/g' \
            -e 's/listen 443 ssl;/listen 18443 ssl;/g' \
            -e 's/listen \[::\]:443 ssl;/listen [::]:18443 ssl;/g' \
            -e 's/listen 8443 ssl/listen 18444 ssl/g' \
            -e 's/listen \[::\]:8443 ssl/listen [::]:18444 ssl/g' \
            "$TMPDIR/config/include/default.conf" "$TMPDIR/config/include/external.conf"
          grep -q 'server_name auth.anolivebranch.dev;' "$TMPDIR/config/hosts/external/authentik.conf"
          grep -q 'server_name proxmox.home.anolivebranch.dev arkay-pve.home.anolivebranch.dev;' "$TMPDIR/config/hosts/internal/proxmox.conf"
          ${nginx.config.services.nginx.package}/bin/nginx -t -e stderr -p "$TMPDIR/" -c "$TMPDIR/nginx.conf"
          touch "$out"
        '';
        nginx-vip = pkgs.runCommand "nginx-homelab-vip-check" { } ''
          test '${nixpkgs.lib.boolToString nginxVip.config.services.keepalived.enable}' = true
          grep -F 'mcast_src_ip fd67:84d2:d793::1234' ${pkgs.writeText "nginx-vip-config" nginxVip.config.services.keepalived.vrrpInstances.VI_NGINX_IPv6_1.extraConfig}
          test '${(builtins.head nginxVip.config.services.keepalived.vrrpInstances.VI_NGINX_IPv4_1.virtualIps).addr}' = '10.3.0.15'
          touch "$out"
        '';
      };
    };
}
