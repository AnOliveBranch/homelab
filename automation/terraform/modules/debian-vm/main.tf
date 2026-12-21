terraform {
  required_providers {
    proxmox = {
      source = "telmate/proxmox"
    }
  }
}

variable "name" {
  type = string
}

variable "tags" {
  type = string
}

variable "memory" {
  type    = number
  default = 2048
}

variable "cores" {
  type    = number
  default = 2
}

resource "proxmox_vm_qemu" "vm" {
  name               = var.name
  tags               = var.tags
  target_node        = "arkay"
  clone              = "debian-13-agent"
  agent              = 1
  full_clone         = true
  start_at_node_boot = true
  protection         = true

  memory = var.memory
  boot   = "order=ide2;scsi0"
  scsihw = "virtio-scsi-pci"

  cpu {
    cores = var.cores
  }

  os_type   = "cloud-init"
  cicustom  = "user=local:snippets/debian-user.yml"
  ipconfig0 = "ip=dhcp"

  disks {
    ide {
      ide2 {
        cloudinit {
          storage = "local-lvm"
        }
      }
    }
    scsi {
      scsi0 {
        disk {
          storage = "local-lvm"
          size    = "20G"
        }
      }
    }
  }

  network {
    id     = 0
    model  = "virtio"
    bridge = "vmbr0"
  }
}

output "ip4" {
  value = proxmox_vm_qemu.vm.default_ipv4_address
}

output "ip6" {
  value = proxmox_vm_qemu.vm.default_ipv6_address
}

output "id" {
  value = proxmox_vm_qemu.vm.id
}
