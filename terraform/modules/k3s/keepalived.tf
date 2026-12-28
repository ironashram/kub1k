locals {
  keepalived_version   = "2.4.3"
  keepalived_sha256    = "80cdce42b899eacbfe26b74792baa4a5b111dcfdbc8ff50f69ca7e4b7a18df75"
  keepalived_image     = "keepalived-v${local.keepalived_version}-x86-64.raw"
  keepalived_image_url = "https://github.com/flatcar/sysext-bakery/releases/download/keepalived-v${local.keepalived_version}/${local.keepalived_image}"
  keepalived_image_dir = "/opt/extensions/keepalived"
  keepalived_check_api = file("${path.module}/files/keepalived-check-api.sh")
  keepalived_service   = file("${path.module}/files/keepalived-service.conf")

  keepalived_configs = [
    for index, ip in var.control_mgmt_ips : templatefile("${path.module}/templates/keepalived.conf.tmpl", {
      node_name = var.control_names[index]
      node_ip   = ip
      peer_ips  = [for peer in var.control_mgmt_ips : peer if peer != ip]
      priority  = 100 + length(var.control_mgmt_ips) - index
      vip       = var.control_plane_vip
    })
  ]
}

resource "null_resource" "keepalived" {
  count = length(var.control_mgmt_ips)

  triggers = {
    md5_keepalived = md5(file("${path.module}/keepalived.tf"))
    md5_config     = md5(local.keepalived_configs[count.index])
    md5_check_api  = md5(local.keepalived_check_api)
    md5_service    = md5(local.keepalived_service)
  }

  provisioner "local-exec" {
    command = <<-EOT
      set -e
      exec 9>${local.k3s_restart_lock}
      flock 9
      ssh ${var.ssh_user}@${var.control_mgmt_ips[count.index]} "echo '${base64encode(local.keepalived_configs[count.index])}' | base64 -d | sudo install -m 0644 -D /dev/stdin /etc/keepalived/keepalived.conf"
      ssh ${var.ssh_user}@${var.control_mgmt_ips[count.index]} "echo '${base64encode(local.keepalived_check_api)}' | base64 -d | sudo install -m 0755 -D /dev/stdin /opt/bin/keepalived-check-api"
      ssh ${var.ssh_user}@${var.control_mgmt_ips[count.index]} "echo '${base64encode(local.keepalived_service)}' | base64 -d | sudo install -m 0644 -D /dev/stdin /etc/systemd/system/keepalived.service.d/20-cpu-priority.conf"
      ssh ${var.ssh_user}@${var.control_mgmt_ips[count.index]} bash <<'REMOTE'
      set -e
      image=${local.keepalived_image_dir}/${local.keepalived_image}
      if ! echo "${local.keepalived_sha256}  $image" | sha256sum --check --status 2>/dev/null; then
        sudo mkdir -p ${local.keepalived_image_dir}
        sudo curl -sfL -o "$image.tmp" ${local.keepalived_image_url}
        echo "${local.keepalived_sha256}  $image.tmp" | sha256sum --check --status
        sudo mv "$image.tmp" "$image"
      fi
      if [ "$(readlink /etc/extensions/keepalived.raw)" != "$image" ]; then
        sudo ln -sfn "$image" /etc/extensions/keepalived.raw
        sudo systemd-sysext refresh
      fi
      sudo systemctl daemon-reload
      sudo /usr/sbin/keepalived --config-test --use-file /etc/keepalived/keepalived.conf
      sudo systemctl restart keepalived
      systemctl is-active keepalived
      REMOTE
    EOT
  }
}
