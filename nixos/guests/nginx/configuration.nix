{ config, lib, modulesPath, pkgs, ... }:

let
  cfg = config.homelab.nginx;
  certName = "anolivebranch.dev";
  nginxConfig = import ./nginx-config.nix pkgs;

  healthCheck = pkgs.writeShellScript "nginx-health" ''
    exec ${pkgs.curl}/bin/curl --noproxy '*' --fail --silent --show-error \
      --max-time 2 http://127.0.0.1:8080/health >/dev/null
  '';

  vrrpInstance = id: address: priority: {
    interface = "eth0";
    state = "BACKUP";
    virtualRouterId = 65;
    inherit priority;
    virtualIps = [ { addr = address; } ];
    trackScripts = [ "chk_nginx" ];
    extraConfig = ''
      advert_int 1
      authentication {
        auth_type PASS
        auth_pass "''${KEEPALIVED_AUTH_PASS}"
      }
    '' + lib.optionalString (id == "IPv6") ''
      mcast_src_ip ${cfg.vip.ipv6Source}
    '';
  };
in
{
  imports = [ (modulesPath + "/virtualisation/proxmox-lxc.nix") ];

  options.homelab.nginx.vip = {
    enable = lib.mkEnableOption "advertising the nginx VIPs with Keepalived";
    ipv6Source = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "This guest's own IPv6 address, without a prefix, for VRRP advertisements.";
    };
  };

  config = {
    system.stateVersion = "26.11";
    networking.hostName = "ct-nginx-nixos";
    image.baseName = "nixos-nginx_26.11_amd64";
    proxmoxLXC.manageHostName = true;
    proxmoxLXC.manageNetwork = false;

    nix.settings.experimental-features = [ "nix-command" "flakes" ];

    services.openssh.enable = true;
    users.users.root.openssh.authorizedKeys.keys =
      let
        keys = lib.splitString "\n" (builtins.readFile ../../../configuration/authorized_keys);
      in
      builtins.filter (key: key != "" && !(lib.hasPrefix "#" key)) keys;

    networking.firewall.allowedTCPPorts = [ 80 443 8443 ];

    # The Nix build cannot access runtime certificates or /var/log/nginx.
    # Nginx still runs nginx -t in its systemd pre-start.
    services.nginx = {
      enable = true;
      validateConfigFile = false;
      enableReload = true;
      httpConfig = ''
        sendfile on;
        tcp_nopush on;
        keepalive_timeout 65;
        gzip on;

        include ${nginxConfig}/http.conf;

        server {
          listen 127.0.0.1:8080;
          server_name localhost;
          access_log off;
          location = /health { return 200 "ok\n"; }
          location / { return 404; }
        }
      '';
    };

    security.acme = {
      acceptTerms = true;
      certs.${certName} = {
        domain = "*.${certName}";
        extraDomainNames = [ "*.home.${certName}" ];
        dnsProvider = "cloudflare";
        dnsResolver = "1.1.1.1:53";
        environmentFile = "/run/secrets/cloudflare-acme.env";
        group = config.services.nginx.group;
        reloadServices = [ "nginx.service" ];
      };
      defaults.email = "contact@anolivebranch.dev";
    };

    systemd.services.nginx = {
      wants = [ "acme-${certName}.service" ];
      after = [ "acme-${certName}.service" ];
      # CAP_SYS_RESOURCE from the generic module is not available in an unprivileged LXC.
      serviceConfig.AmbientCapabilities = lib.mkForce [ "CAP_NET_BIND_SERVICE" ];
      serviceConfig.CapabilityBoundingSet = lib.mkForce [ "CAP_NET_BIND_SERVICE" ];
    };

    systemd.tmpfiles.rules = [
      "d /var/lib/nginx/custom 0755 root root -"
    ];

    assertions = [
      {
        assertion = !cfg.vip.enable || (
          cfg.vip.ipv6Source != null
          && lib.hasInfix ":" cfg.vip.ipv6Source
          && !(lib.hasInfix "/" cfg.vip.ipv6Source)
        );
        message = "Set homelab.nginx.vip.ipv6Source to this guest's own IPv6 address without a prefix before enabling VIPs.";
      }
    ];

    services.keepalived = lib.mkIf cfg.vip.enable {
      enable = true;
      openFirewall = true;
      enableScriptSecurity = true;
      secretFile = "/run/secrets/keepalived.env";
      extraGlobalDefs = "router_id nginx-nixos";
      vrrpScripts.chk_nginx = {
        script = toString healthCheck;
        user = "keepalived_script";
        interval = 3;
        timeout = 3;
        fall = 3;
        rise = 2;
      };
      vrrpInstances = {
        VI_NGINX_IPv4_1 = vrrpInstance "IPv4" "10.3.0.15" 90;
        VI_NGINX_IPv6_1 = vrrpInstance "IPv6" "fd67:84d2:d793:0:bfee:d254:23e3:4a1b/64" 90;
      };
    };

    users.users.keepalived_script = lib.mkIf cfg.vip.enable {
      isSystemUser = true;
      group = "keepalived_script";
    };
    users.groups.keepalived_script = lib.mkIf cfg.vip.enable { };
  };
}
