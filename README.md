Repo for homelab configs

## Provisioning the Nginx VM

Install Ansible and the required collections on the control machine:

```sh
ansible-galaxy collection install -r ansible/modules/requirements.yml
ansible-playbook -i localhost, ansible/terraform/apply-playbook.yml --ask-vault-pass
ansible-playbook -i localhost, ansible/deploy/deploy-nginx-playbook.yml --ask-vault-pass
```

The apply playbook manages the Terraform configuration independently. The Nginx
playbook reads the VM address from the current Terraform state and does not
apply Terraform. To update Nginx without repeating the shared VM setup, run
the deploy playbook with `vm_setup` skipped, or run only the standalone update
playbook:

```sh
ansible-playbook -i localhost, ansible/deploy/deploy-nginx-playbook.yml --ask-vault-pass --skip-tags vm_setup
ansible-playbook -i localhost, ansible/update/update-nginx-playbook.yml
```

By default, the shared VM setup upgrades packages and may reboot the VM.
The shared VM playbook requires `vm_hosts` to be set to the target inventory
group or host pattern, whether imported or run directly. Each host needs
`ansible_user` and `vm_hostname` set. SSH keys from `ssh/authorized_keys` are
added without removing existing keys, including the cloud-init bootstrap key;
removing a key from the file does not revoke it.

The shared playbook checks `/var/run/reboot-required` and uses `needrestart` to
detect an outdated running kernel, then reboots if either reports it necessary.
The marker is only present when installed software creates it. To inspect the
kernel check manually, run `sudo needrestart -b -k`: `NEEDRESTART-KSTA` is 1
when current, 2 or 3 when a kernel upgrade is pending, and 0 when unknown.
Other updates may require service restarts without requiring a reboot.

Terraform's state is local and ignored by Git. Run Terraform on the machine
with the existing state, or securely transfer that state and its backup before
provisioning elsewhere. Review the plan before applying, especially after
moving the VM into the module; do not apply unexpected replacements or creates.

The playbooks that use `ansible/vault.yml` load it at runtime, so syntax checks
and linting do not need a vault password. The vault file is ignored by Git and
must be supplied locally for operations that need it.

The Nginx deploy playbook also uses Terraform's `nginx_vm_ip6` output as the
keepalived IPv6 source address. Set `keepalived_auth_pass` in `ansible/vault.yml`
to the same 1-8 character password (without whitespace) used by the backup
Nginx node for VRRP authentication.

To destroy all resources managed by the current Terraform workspace, using the
same local state and vaulted credentials:

```sh
ansible-playbook -i localhost, ansible/terraform/destroy-playbook.yml --ask-vault-pass
```

Review the destroy plan and type `destroy` to apply it.

## NixOS guests

The [NixOS nginx guest guide](nixos/guests/nginx/README.md) covers building a
Proxmox LXC template, provisioning it separately from the Debian VM with
Terraform, and an optional Keepalived VIP cutover.
