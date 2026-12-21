module "nginx" {
  source = "../modules/debian-vm"

  name = "vm-nginx"
  tags = "terraform,nginx"
}

moved {
  from = proxmox_vm_qemu.nginx
  to   = module.nginx.proxmox_vm_qemu.vm
}

output "nginx_vm_ip4" {
  value = module.nginx.ip4
}

output "nginx_vm_ip6" {
  value = module.nginx.ip6
}

output "nginx_vm_id" {
  value = module.nginx.id
}
