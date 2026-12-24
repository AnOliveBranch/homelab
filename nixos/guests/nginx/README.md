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
uses `ostype = "nixos"` so Proxmox writes `/etc/systemd/network/eth0.network`;
`unmanaged` skips that setup, leaving systemd-networkd with no `eth0` network
configuration. The NixOS module sets the guest hostname and root SSH keys from
[`configuration/authorized_keys`](../../../configuration/authorized_keys).
Use Proxmox's console to recover if SSH is unavailable. The LXC is
unprivileged by default; keep it that way unless VIP testing demonstrates
that your Proxmox policy requires otherwise.

### Finding the guest IP

LXCs do not use the QEMU guest agent. The Terraform provider does not expose
the dynamically assigned IPv4/IPv6 addresses, so its outputs show the node and
container ID, not a DHCP lease or SLAAC address.
`terraform output -raw network_inspection` prints a command to run **on the
Proxmox node**. For the existing guest:

```sh
# On arkay (the Proxmox host, as root):
pct status 103
pct exec 103 -- /run/current-system/sw/bin/ip -br addr show dev eth0
pct exec 103 -- /run/current-system/sw/bin/networkctl status eth0
pct exec 103 -- /run/current-system/sw/bin/cat /etc/systemd/network/eth0.network
```

If the guest was already created as `unmanaged`, apply the updated Terraform
configuration, then restart the container to apply the OS-type change:

```sh
# On your Terraform machine:
terraform apply -var='ostemplate=local:vztmpl/nixos-nginx_26.11_amd64.tar.xz'

# On arkay:
pct shutdown 103
pct start 103
pct exec 103 -- /run/current-system/sw/bin/cat /etc/systemd/network/eth0.network
```

If the file is still missing, the running guest needs a network change to
trigger Proxmox's network setup. On `arkay`, save the current `net0` value
and temporarily switch to manual mode, then restore it; this preserves the
MAC address and any other options:

```sh
net0=$(pct config 103 | sed -n 's/^net0: //p')
test -n "$net0" || exit 1
pct set 103 --net0 "$(printf '%s' "$net0" | sed -e 's/\(^\|,\)ip=[^,]*/\1ip=manual/' -e 's/\(^\|,\)ip6=[^,]*/\1ip6=manual/')"
pct set 103 --net0 "$net0"
pct exec 103 -- /run/current-system/sw/bin/networkctl reload
pct exec 103 -- /run/current-system/sw/bin/networkctl reconfigure eth0
pct exec 103 -- /run/current-system/sw/bin/ip -br addr show dev eth0
```

If the file exists but there is no address, inspect
`pct exec 103 -- /run/current-system/sw/bin/journalctl -u systemd-networkd -n 50 --no-pager`.
An IPv6 link-local `fe80::` address alone is not a usable remote SSH address;
wait for DHCP/SLAAC or check the bridge and router configuration. With this
guest's SSH configuration, NixOS opens port 22 in the firewall automatically.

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

Lego uses the public resolver `1.1.1.1:53` to discover the Cloudflare zone.
The internal DNS resolver reports `home.anolivebranch.dev` as a separate
zone, but public DNS puts it under `anolivebranch.dev`. Without the public
resolver, Lego can validate `*.anolivebranch.dev` and then fail for
`*.home.anolivebranch.dev` with `cloudflare: failed to find zone
home.anolivebranch.dev.: zone could not be found`. This does not mean the
token is missing; it means Lego was looking for the wrong Cloudflare zone.
To verify public DNS from your workstation:

```sh
dig @1.1.1.1 SOA _acme-challenge.home.anolivebranch.dev
```

The authority section should report `anolivebranch.dev` with Cloudflare
nameservers. No separate Cloudflare zone or CNAME is needed for this setup.

After the guest is reachable, deploy from the repository root on Fedora (or
another workstation with Nix). The flake provides `nixos-rebuild`, so it does
not need to be installed system-wide and the workstation does not need to run
NixOS:

```sh
nix run .#nixos-rebuild -- --help
nix run .#nixos-rebuild -- switch \
  --flake .#ct-nginx-nixos \
  --target-host root@<guest-address>
```

Replace `<guest-address>` with the actual IPv4 or IPv6 address, without angle
brackets. The command builds locally by default, copies the build closure over
SSH, and activates it on the guest as root. The Fedora machine needs Nix and
SSH access using one of the guest's authorized keys. The guest already has
Nix; no second NixOS machine is required. To build on the guest instead (for
example, to avoid a large local build), add `--build-host root@<guest-address>`
to the same command; Fedora still evaluates the flake locally.

If the copy step fails with `Bad owner or permissions on
/etc/ssh/ssh_config.d/20-systemd-ssh-proxy.conf`, this can happen with a
rootless Nix installation on Fedora: Nix's user namespace presents Fedora's
root-owned SSH configuration as owned by `nobody`, which OpenSSH rejects.
If you do not need custom SSH configuration, bypass the system config for
this command:

```sh
NIX_SSHOPTS='-F /dev/null' nix run .#nixos-rebuild -- switch \
  --flake .#ct-nginx-nixos \
  --target-host root@<guest-address>
```

This still uses normal SSH keys and `known_hosts`; it only skips SSH config
files. If you have a user-owned `~/.ssh/config` that you need, use
`NIX_SSHOPTS="-F $HOME/.ssh/config"` instead. Do not change permissions on
Fedora's system SSH files to work around this.

The generated template already contains the initial configuration; normal
changes can be deployed over SSH without rebuilding/recreating the LXC. If
you prefer a bare `nixos-rebuild` command, `nix shell .#nixos-rebuild` opens
a shell with it available.

Check nginx and ACME from inside the guest:

```sh
sudo systemctl status nginx acme-anolivebranch.dev
sudo journalctl -u acme-order-renew-anolivebranch.dev -n 50 --no-pager
sudo systemctl reload nginx
curl -fsS http://127.0.0.1:8080/health
test -e /var/lib/acme/anolivebranch.dev/acme-success && echo "Real ACME certificate installed"
```

The reload runs `nginx -t` before reloading; it is useful when `nginx` itself
is not on the guest's shell `PATH`. The health endpoint should return `ok`.

If a switch reports `status 4` for ACME, inspect the renewal journal for the
underlying error before changing credentials:

```sh
sudo journalctl -u acme-order-renew-anolivebranch.dev -n 100 --no-pager
sudo systemctl restart acme-order-renew-anolivebranch.dev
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

Test via the guest's direct IPv4 from your workstation without changing DNS
or VIPs. `--resolve` overrides DNS for that hostname and port only;
`--noproxy '*'` avoids an environment proxy. Do not use `-k`: normal HTTPS
checks should verify the certificate and hostname.

```sh
guest=10.3.185.224

# External host: HTTP redirects to HTTPS; HTTPS reaches Authentik.
curl -sS --noproxy '*' --resolve "auth.anolivebranch.dev:80:$guest" \
  -D - -o /dev/null http://auth.anolivebranch.dev/
curl -sS --noproxy '*' --resolve "auth.anolivebranch.dev:443:$guest" \
  -D - -o /dev/null https://auth.anolivebranch.dev/

# Internal host: Proxmox should return 200.
curl -sS --noproxy '*' --resolve "proxmox.home.anolivebranch.dev:443:$guest" \
  -D - -o /dev/null https://proxmox.home.anolivebranch.dev/

# Jellyfin: the root redirects to /web/, which should return 200.
curl -sS --noproxy '*' --resolve "jellyfin.anolivebranch.dev:443:$guest" \
  -D - -o /dev/null https://jellyfin.anolivebranch.dev/
curl -sS --noproxy '*' --resolve "jellyfin.anolivebranch.dev:443:$guest" \
  -D - -o /dev/null https://jellyfin.anolivebranch.dev/web/
```

Auth should return `301` on HTTP and `302` to its login flow on HTTPS.
Look for `x-served-by` and `strict-transport-security` in the HTTPS headers.
To verify the live certificate from Fedora (without needing `openssl` in the
guest):

```sh
openssl s_client -connect "$guest:443" -servername auth.anolivebranch.dev \
  -verify_hostname auth.anolivebranch.dev -verify_return_error </dev/null \
  2>/dev/null | openssl x509 -noout -issuer -dates -ext subjectAltName
```

Expect Let's Encrypt and both wildcard SANs: `*.anolivebranch.dev` and
`*.home.anolivebranch.dev`.

Port `8443` expects HAProxy PROXY protocol, not plain HTTPS. The first
command should fail (for example, curl exit `35` / connection reset); the
second should return Authentik's `302`:

```sh
curl -sS --noproxy '*' --max-time 5 \
  --resolve "auth.anolivebranch.dev:8443:$guest" \
  -o /dev/null https://auth.anolivebranch.dev:8443/
curl -sS --noproxy '*' --max-time 8 --haproxy-protocol \
  --resolve "auth.anolivebranch.dev:8443:$guest" \
  -D - -o /dev/null https://auth.anolivebranch.dev:8443/
```

The second command proves the listener understands PROXY protocol, not that
the VPS path works. Also test from the VPS itself to verify its WireGuard
source is trusted and forwarding works end to end. Keep the Debian VM running
until the NixOS guest passes these checks. Do not change DNS/VIPs during the
first rollout.

For a later NixOS host with Incus, split out a hardware/Incus host config
under `nixos/hosts` and use `virtualisation.incus.enable = true` plus
`networking.nftables.enable = true` (NixOS rejects Incus with iptables).
The same nginx guest configuration can be reused after replacing only the
Proxmox-specific module/networking setup with the Incus equivalent; Incus
also needs an appropriate NixOS guest image and its own network/VIP policy.
The existing `nginx-compose.yaml` is a different docker-based proxy; it
is not the source for this guest.
