# NixOS nginx on Proxmox

This is a separate guest; it does not change the Debian VM or its Terraform
state. It reuses the checked-in nginx configuration, but NixOS owns nginx,
ACME, and optional Keepalived. The guest is a BACKUP by default if VIPs are
enabled, and VIPs are disabled by default. The Terraform workspace is
[`automation/terraform/nginx-nixos`](../../../automation/terraform/nginx-nixos).

## Build and provision

From the repository root, with Nix installed and flakes enabled:

```sh
# Needed only while these new files are uncommitted: Git-backed flakes ignore untracked files.
git add -N flake.nix flake.lock nixos/guests/nginx
nix flake check
nix build .#nginx-lxc
ls -l result/tarball/
```

The build produces `nixos-nginx_26.11_amd64.tar.xz`. Copy it to Proxmox's
template storage, e.g.
`/var/lib/vz/template/cache/` on `arkay`, as
`nixos-nginx_26.11_amd64.tar.xz`. The version in the name is only a label;
rename a newly built template when you want to distinguish it. An alternative
is `nix run github:nix-community/nixos-generators -- --format proxmox-lxc`,
but that generic template does **not** include this guest's configuration.
Use this repository's build for the preconfigured guest.

If `result` is a broken symlink but `nix build` succeeds, check whether Nix
is using a rootless store. On Linux, without a writable `/nix/var/nix` or a
daemon socket, Nix can store files under `~/.local/share/nix/root/nix/store`
while still printing and linking to `/nix/store/...`. If `/nix/store` is not
available to your shell, export the archive to a regular file instead:

```sh
store_path=$(nix build --no-link --print-out-paths .#nginx-lxc)
nix store cat "$store_path/tarball/nixos-nginx_26.11_amd64.tar.xz" \
  > /tmp/nixos-nginx_26.11_amd64.tar.xz
xz -t /tmp/nixos-nginx_26.11_amd64.tar.xz
```

If you also want `result` to work in this environment, point it at the
physical store location after confirming that location exists:

```sh
test -d "$HOME/.local/share/nix/root$store_path" &&
  ln -sfnT "$HOME/.local/share/nix/root$store_path" result
ls -lh result/tarball/
```

The next plain `nix build` may recreate the broken link in a rootless setup;
use `--no-link` and `nix store cat` if you only need the archive.

Then run Terraform from the new workspace (the provider uses the same
`PM_API_TOKEN_ID` and `PM_API_TOKEN_SECRET` variables as the existing VM):

```sh
cd automation/terraform/nginx-nixos
terraform init
terraform plan -var='ostemplate=local:vztmpl/nixos-nginx_26.11_amd64.tar.xz'
terraform apply -var='ostemplate=local:vztmpl/nixos-nginx_26.11_amd64.tar.xz'
terraform output
```

The workspace is intentionally separate from the Debian VM's local state.
Its own state must also be retained and backed up. The LXC is protected in
Proxmox; disable protection before an intentional destroy. The template is
ignored after creation so an updated template name cannot replace the guest;
deploy updates with `nixos-rebuild` instead.

The default IPv4 is DHCP and IPv6 is SLAAC. To use static networking, supply
`ipv4_address`/`ipv6_address` (CIDR), and `ipv4_gateway`/`ipv6_gateway` as
appropriate. The NixOS guest leaves network management to Proxmox. Terraform
uses `ostype = "unmanaged"` to avoid applying another distribution's setup;
the NixOS module sets the guest hostname and root SSH keys from
[`configuration/authorized_keys`](../../../configuration/authorized_keys).
Use Proxmox's console to recover if SSH is unavailable. The LXC is
unprivileged by default; keep it that way unless VIP testing demonstrates
that your Proxmox policy requires otherwise.

## Secrets and deployment

Create the secret directory in the guest and provision a Cloudflare token
outside Git and the Nix store. The file must have the environment variable
expected by Lego (not Certbot's `cloudflare.ini` format):

```sh
sudo mkdir -p /run/secrets
sudo install -m 0600 -o root -g root /dev/null /run/secrets/cloudflare-acme.env
sudoedit /run/secrets/cloudflare-acme.env
```

Its contents should be `CLOUDFLARE_DNS_API_TOKEN=...` (the actual token,
without quotes). Use a token scoped to DNS edit for the zones you own and
zone read. The secret is required for renewal; put it in a persistent secret
manager or provide it again after reboot. The service looks under `/run`,
not `/etc`, so a reboot without re-provisioning leaves it unavailable.

After the guest is reachable, deploy from the repository root:

```sh
nixos-rebuild switch --flake .#ct-nginx-nixos --target-host root@<guest-address>
```

NixOS 26.11 includes the `nixos-rebuild` command in its tooling; the local
machine needs Nix and SSH access. For a guest with no local Nix tooling, copy
the closure to it and run `nixos-rebuild` there, or use a machine with Nix.
The generated template already contains the initial configuration; normal
changes can be deployed over SSH without rebuilding/recreating the LXC.

Check nginx, ACME and certificate access:

```sh
sudo systemctl status nginx acme-anolivebranch.dev
sudo journalctl -u acme-order-renew-anolivebranch.dev -n 50 --no-pager
sudo nginx -t
curl -fsS http://127.0.0.1:8080/health
sudo openssl x509 -in /var/lib/acme/anolivebranch.dev/fullchain.pem -noout -issuer -dates
```

The module generates a temporary self-signed certificate so nginx can start
before ACME succeeds; it must not be mistaken for a successful issuance.
Keep the guest's `/var/lib/acme` across rebuilds/backups. The existing
Certbot certificate is not copied; the guest issues a separate certificate.
If you plan to keep both nodes, consider the CA's rate limits and retain
the current node as a fallback.

The existing nginx files are copied into the Nix store. The optional
`/data/nginx/custom/server_proxy.conf` include now resolves to
`/var/lib/nginx/custom/server_proxy.conf`; copy any manually maintained
configuration there if it exists on the Debian VM. Logs are now written
under `/var/log/nginx`.

## VIP cutover (optional)

Before enabling Keepalived, make sure this guest is a healthy backup and
does not advertise either VIP. Keepalived is disabled by default. To enable
it, set `homelab.nginx.vip.enable = true` and
`homelab.nginx.vip.ipv6Source = "..."` in
[`configuration.nix`](configuration.nix) to **this guest's own IPv6 address**
(not the VIP and not a CIDR). The configuration uses `eth0`, VRID `65`,
IPv4 `10.3.0.15`, IPv6 `fd67:84d2:d793:0:bfee:d254:23e3:4a1b/64`,
and priority `90`. It matches the checked-in Debian backup priority. Do not
enable VIPs on multiple backup nodes without checking the active peer and
its priority; an existing node can be `MASTER` with priority `100`.

Provision `/run/secrets/keepalived.env` as root, mode `0600`, containing
`KEEPALIVED_AUTH_PASS=...` (the same 1–8-character password as the peers).
It must not contain whitespace or shell metacharacters. Do not put it in
Git or in the Nix store. Re-provision it after a reboot.

The guest opens VRRP and AH in its firewall when Keepalived is enabled.
Proxmox/bridge firewall rules must also permit VRRP between peers. An
unprivileged LXC may not have `CAP_NET_ADMIN` for VIP assignment or
`CAP_NET_RAW` for VRRP; nesting alone is not a grant of these capabilities.
If testing shows that your Proxmox policy needs a privileged LXC, create a
separate guest with `unprivileged=false` and test again; privileged
containers have weaker host isolation. Do not enable VIPs until you have
verified this guest can acquire and release them and that the existing
master can take them back.

```sh
sudo systemctl status keepalived
sudo journalctl -u keepalived -n 50 --no-pager
ip -4 addr show dev eth0
ip -6 addr show dev eth0
```

The legacy [Keepalived config](../../../configuration/keepalived/nginx-backup.conf)
references `/etc/keepalived/check_nginx.sh`, but the Debian playbook installs
`nginx-check.sh` instead. The legacy script also ends with an `if` and can
report success after a failed curl. The NixOS guest uses a separate
store-backed health script that directly returns curl's failure status. It
does not depend on the legacy paths.

## Testing and later Incus migration

Test via direct addresses without changing DNS: use `curl --resolve` for
an internal and external host, and check the expected redirect/HTTP status,
TLS certificate, and backend. Also verify port `8443` is not exposed as
plain HTTPS: it expects PROXY protocol, and trusts only the configured VPS
WireGuard source. Keep the Debian VM running until the NixOS guest has
passed these checks. Do not change DNS/VIPs during the first rollout.

For a later NixOS host with Incus, split out a hardware/Incus host config
under `nixos/hosts` and use `virtualisation.incus.enable = true` plus
`networking.nftables.enable = true` (NixOS rejects Incus with iptables).
The same nginx guest configuration can be reused after replacing only the
Proxmox-specific module/networking setup with the Incus equivalent; Incus
also needs an appropriate NixOS guest image and its own network/VIP policy.
The existing `nginx-compose.yaml` is a different docker-based proxy; it
is not the source for this guest.
