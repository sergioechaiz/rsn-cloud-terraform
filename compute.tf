# ==================================================
# RSN-Cloud - Infraestructura de computacion EC2
# ==================================================

# --------------------------------------------------
# 1. Seleccion de la AMI oficial Amazon Linux 2023
# --------------------------------------------------

data "aws_ami" "al2023" {
  most_recent = var.ami_id == null
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-kernel-6.1-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }

  # Permite seleccionar una AMI especifica
  dynamic "filter" {
    for_each = var.ami_id == null ? [] : [var.ami_id]

    content {
      name   = "image-id"
      values = [filter.value]
    }
  }
}

# --------------------------------------------------
# 2. Renderizado del script User Data
# --------------------------------------------------

locals {
  bootstrap = replace(
    templatefile("${path.module}/templates/user-data.sh.tftpl", {
      region      = local.region
      db_host     = aws_db_instance.main.address
      secret_arn  = aws_db_instance.main.master_user_secret[0].secret_arn
      bucket_name = aws_s3_bucket.static.bucket

      app_b64  = filebase64("${path.module}/app/app.py")
      req_b64  = filebase64("${path.module}/app/requirements.txt")
      html_b64 = filebase64("${path.module}/app/templates/index.html")
    }),
    "\r\n",
    "\n"
  )

  # Codificacion externa requerida por Launch Template
  bootstrap_b64 = base64encode(local.bootstrap)

  # Calculo exacto del tamano original en bytes
  bootstrap_bytes = (
    length(local.bootstrap_b64) * 3 / 4 -
    (
      endswith(local.bootstrap_b64, "==") ? 2 :
      endswith(local.bootstrap_b64, "=") ? 1 : 0
    )
  )
}

# --------------------------------------------------
# 3. Creacion del Launch Template
# --------------------------------------------------

resource "aws_launch_template" "web" {
  name_prefix   = "RSN-LT-Web-"
  image_id      = data.aws_ami.al2023.id
  instance_type = var.instance_type

  update_default_version = true

  # Script de aprovisionamiento automatizado
  user_data = local.bootstrap_b64

  # ------------------------------------------------
  # 4. Asociacion del perfil IAM
  # ------------------------------------------------

  iam_instance_profile {
    name = local.app_profile
  }

  # ------------------------------------------------
  # 5. Configuracion de la interfaz de red
  # ------------------------------------------------

  network_interfaces {
    device_index                = 0
    associate_public_ip_address = false
    security_groups             = [aws_security_group.main["Web"].id]
    delete_on_termination       = true
  }

  # ------------------------------------------------
  # 6. Seguridad del servicio de metadatos IMDSv2
  # ------------------------------------------------

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # ------------------------------------------------
  # 7. Monitorizacion mediante CloudWatch
  # ------------------------------------------------

  monitoring {
    enabled = var.detailed_monitoring
  }

  # ------------------------------------------------
  # 8. Gestion de creditos de CPU
  # ------------------------------------------------

  credit_specification {
    cpu_credits = "standard"
  }

  # ------------------------------------------------
  # 9. Configuracion del volumen raiz EBS
  # ------------------------------------------------

  block_device_mappings {
    device_name = data.aws_ami.al2023.root_device_name

    ebs {
      volume_type           = "gp3"
      volume_size           = var.root_volume_gib
      encrypted             = true
      delete_on_termination = true
    }
  }

  # ------------------------------------------------
  # 10. Etiquetado de las instancias EC2
  # ------------------------------------------------

  tag_specifications {
    resource_type = "instance"

    tags = merge(local.common_tags, {
      Name = "RSN-Web"
    })
  }

  # ------------------------------------------------
  # 11. Etiquetado de los volumenes EBS
  # ------------------------------------------------

  tag_specifications {
    resource_type = "volume"

    tags = merge(local.common_tags, {
      Name = "RSN-Web-EBS"
    })
  }

  # Etiqueta del propio Launch Template
  tags = {
    Name = "RSN-LT-Web"
  }

  # ------------------------------------------------
  # 12. Validacion del limite de User Data
  # ------------------------------------------------

  lifecycle {
    precondition {
      condition     = local.bootstrap_bytes <= 16384
      error_message = "User Data excede el limite de 16 KiB."
    }
  }

  # ------------------------------------------------
  # 13. Dependencias explicitas de aprovisionamiento
  # ------------------------------------------------

  depends_on = [
    aws_iam_role_policy.app,
    aws_iam_role_policy_attachment.ssm,
    aws_s3_bucket_policy.static,
    aws_s3_object.assets,
    aws_vpc_endpoint.s3
  ]
}