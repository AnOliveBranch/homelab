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

resource "proxmox_vm_qemu" "test" {
  name        = "terraform-test"
  target_node = "arkay"
  clone       = "debian-13-agent"
  agent = 1
  full_clone  = true

  memory = 2048
  boot   = "order=ide2;scsi0"
  scsihw = "virtio-scsi-pci"

  cpu {
      cores = 2
  }

  os_type   = "cloud-init"
  ciuser    = "debian"
  ipconfig0 = "ip=dhcp"
  sshkeys   = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKU28zqqTDDNygdo4BBRw1NN7Eu/+sKLDi+gzeEQTHRy"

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

output "vm_ip" {
  value = proxmox_vm_qemu.test.default_ipv4_address
}