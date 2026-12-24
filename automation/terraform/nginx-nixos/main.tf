terraform {
  required_providers {
    proxmox = {
      source  = "telmate/proxmox"
      version = "3.0.2-rc10"
    }
  }
}

provider "proxmox" {
  pm_api_url = "https://proxmox.home.anolivebranch.dev/api2/json"
}

variable "target_node" {
  type    = string
  default = "arkay"
}

variable "vmid" {
  type        = number
  description = "Proxmox VMID; 0 selects the next available ID."
  default     = 0
}

variable "ostemplate" {
  type        = string
  description = "Uploaded NixOS template, e.g. local:vztmpl/nixos-nginx_26.11_amd64.tar.xz."
}

variable "ipv4_address" {
  type        = string
  description = "Static IPv4 CIDR, dhcp, or manual."
  default     = "dhcp"
}

variable "ipv6_address" {
  type        = string
  description = "Static IPv6 CIDR, auto, dhcp, or manual."
  default     = "auto"
}

variable "ipv4_gateway" {
  type    = string
  default = null
}

variable "ipv6_gateway" {
  type    = string
  default = null
}

variable "disk_size" {
  type        = string
  description = "The Nix store and deployment generations need room to grow."
  default     = "20G"
}

variable "memory" {
  type    = number
  default = 2048
}

variable "cores" {
  type    = number
  default = 2
}

variable "unprivileged" {
  type        = bool
  description = "Keep enabled unless a tested VIP requirement needs a privileged container."
  default     = true
}

resource "proxmox_lxc" "nginx" {
  target_node  = var.target_node
  vmid         = var.vmid == 0 ? null : var.vmid
  hostname     = "ct-nginx-nixos"
  ostemplate   = var.ostemplate
  ostype       = "nixos"
  cmode        = "console"
  onboot       = true
  start        = true
  protection   = true
  unprivileged = var.unprivileged
  memory       = var.memory
  cores        = var.cores
  swap         = 0
  tags         = "terraform;nixos;nginx"

  features {
    nesting = true
  }

  rootfs {
    storage = "local-lvm"
    size    = var.disk_size
  }

  network {
    name   = "eth0"
    bridge = "vmbr0"
    ip     = var.ipv4_address
    ip6    = var.ipv6_address
    gw     = var.ipv4_gateway
    gw6    = var.ipv6_gateway
  }

  lifecycle {
    ignore_changes = [ostemplate]
  }
}

output "container_id" {
  value = proxmox_lxc.nginx.vmid
}

output "container_node" {
  value = proxmox_lxc.nginx.current_node
}

output "network_inspection" {
  description = "Run on container_node to see addresses assigned inside the guest; DHCP/SLAAC addresses are not Terraform outputs."
  value       = format("pct exec %d -- /run/current-system/sw/bin/ip -br addr show dev eth0", proxmox_lxc.nginx.vmid)
}
