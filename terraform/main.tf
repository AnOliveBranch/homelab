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
  name         = "terraform-test"
  target_node  = "arkay"
  force_create = true

  boot   = "order=ide2;scsi0"
  memory = 2048

  cpu {
    cores = 2
  }

  scsihw = "virtio-scsi-pci"

  disk {
    slot = "ide2"
    type = "cdrom"
    iso  = "hermaeus:iso/debian-13.8.0-amd64-netinst.iso"
  }

  disk {
    slot    = "scsi0"
    type    = "disk"
    storage = "local-lvm"
    size    = "20G"
  }

  network {
    id     = 0
    model  = "virtio"
    bridge = "vmbr0"
  }
}
