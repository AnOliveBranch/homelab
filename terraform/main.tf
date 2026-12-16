terraform {
  required_providers {
    proxmox = {
      source  = "Terraform-for-Proxmox/proxmox"
      version = "0.0.1"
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

  iso    = "hermaeus:iso/debian-13.8.0-amd64-netinst.iso"
  boot   = "order=ide2;scsi0"
  cores  = 2
  memory = 2048

  scsihw = "virtio-scsi-pci"

  disk {
    type    = "scsi"
    storage = "local-lvm"
    size    = "20G"
  }

  network {
    model  = "virtio"
    bridge = "vmbr0"
  }
}