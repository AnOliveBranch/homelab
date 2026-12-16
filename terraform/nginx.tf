variable "cloudflare_token" {
  type = string
}

resource "proxmox_vm_qemu" "nginx" {
  name        = "vm-nginx"
  tags        = "terraform,nginx"
  target_node = "arkay"
  clone       = "debian-13-agent"
  agent       = 1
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

  connection {
    type    = "ssh"
    host    = self.default_ipv4_address
    user    = self.ciuser
    agent   = true
    timeout = "5m"
  }

  provisioner "remote-exec" {
    inline = [
      "cloud-init status --wait",
      "sudo apt update && sudo apt full-upgrade -y",
      "sudo apt install -y git nginx snapd",
      "sudo snap install --classic certbot",
      "sudo ln -s /snap/bin/certbot /usr/local/bin/certbot",
      "sudo snap set certbot trust-plugin-with-root=ok",
      "sudo snap install certbot-dns-cloudflare",
      "sudo mkdir -p /etc/letsencrypt",
      "echo 'dns_cloudflare_api_token = ${var.cloudflare_token}' | sudo tee /etc/letsencrypt/cloudflare.ini",
      "sudo chmod 600 /etc/letsencrypt/cloudflare.ini",
      "sudo certbot certonly -n --agree-tos -m contact@anolivebranch.dev --dns-cloudflare --dns-cloudflare-credentials /etc/letsencrypt/cloudflare.ini --dns-cloudflare-propagation-seconds 30 -i nginx -d \"*.anolivebranch.dev\" -d \"*.home.anolivebranch.dev\"",
      "sudo certbot renew --dry-run",
      "git clone https://github.com/AnOliveBranch/homelab.git",
      "cd homelab/nginx",
      "sudo mkdir -p /data/logs",
      "sudo mkdir -p /etc/nginx/conf.d",
      "sudo chown -R www-data:www-data /data/logs",
      "sudo cp -r include /etc/nginx/conf.d/",
      "sudo cp -r hosts /etc/nginx/conf.d/",
      "sudo cp http.conf /etc/nginx/conf.d/00-proxy-http.conf",
      "sudo chown -R www-data:www-data /etc/nginx/conf.d",
      "sudo nginx -t && sudo nginx -s reload",
      "sudo reboot"
    ]
  }
}

output "nginx_vm_ip4" {
  value = proxmox_vm_qemu.nginx.default_ipv4_address
}

output "nginx_vm_ip6" {
  value = proxmox_vm_qemu.nginx.default_ipv6_address
}

output "nginx_vm_id" {
  value = proxmox_vm_qemu.nginx.id
}
