# ==================================================
# RSN-Cloud - Pruebas automatizadas de infraestructura
# ==================================================

# --------------------------------------------------
# 1. Proveedor AWS simulado
# No se crean recursos reales
# Sintaxis de mocking disponible desde Terraform 1.7.
# Las aserciones se limitan a valores definidos en la configuracion.
# --------------------------------------------------

mock_provider "aws" {

  mock_data "aws_s3_bucket" {
    defaults = {
      arn           = "arn:aws:s3:::rsn-cloud-123456789012-us-east-1"
      bucket_region = "us-east-1"
    }
  }

  mock_data "aws_ami" {
    defaults = {
      id               = "ami-0123456789abcdef0"
      root_device_name = "/dev/xvda"
    }
  }

  mock_data "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::123456789012:role/LabRole"
    }
  }

  mock_data "aws_iam_instance_profile" {
    defaults = {
      role_name = "LabRole"
    }
  }
}

# --------------------------------------------------
# 2. Variables del entorno simulado
# --------------------------------------------------

variables {
  use_existing_s3_bucket = true
  account_id             = "123456789012"
  aws_profile            = "academy"
  use_lab_role           = true
  lab_role_name          = "LabRole"
  lab_instance_profile   = "LabInstanceProfile"
  enable_s3_endpoint     = true
  enable_ssm             = false
  instance_type          = "t3.micro"
  db_instance_class      = "db.t3.micro"
  postgres_version       = "16"
  root_volume_gib        = 8
  detailed_monitoring    = true
  ami_id                 = null
}

# --------------------------------------------------
# 3. Prueba de arquitectura y seguridad
# Modalidad AWS Academy
# --------------------------------------------------

run "topology" {
  command = plan

  # Infraestructura de red

  assert {
    condition     = aws_vpc.main.cidr_block == "10.20.0.0/16"
    error_message = "VPC CIDR incorrecto."
  }

  assert {
    condition = (
      length(aws_subnet.public) == 2 &&
      length(aws_subnet.app) == 2 &&
      length(aws_subnet.db) == 2
    )
    error_message = "Se esperan seis subredes."
  }

  assert {
    condition = alltrue([
      for s in concat(values(aws_subnet.app), values(aws_subnet.db)) :
      !s.map_public_ip_on_launch
    ])
    error_message = "Las subredes privadas no deben asignar IP publica."
  }

  # Reglas de acceso entre capas

  assert {
    condition = (
      length(aws_security_group.main) == 3 &&
      aws_vpc_security_group_ingress_rule.alb_http.cidr_ipv4 == "0.0.0.0/0" &&
      aws_vpc_security_group_ingress_rule.alb_http.from_port == 80 &&
      aws_vpc_security_group_ingress_rule.alb_http.to_port == 80 &&
      aws_vpc_security_group_ingress_rule.web_http.from_port == 80 &&
      aws_vpc_security_group_ingress_rule.web_http.to_port == 80 &&
      aws_vpc_security_group_ingress_rule.rds_postgres.from_port == 5432 &&
      aws_vpc_security_group_ingress_rule.rds_postgres.to_port == 5432
    )
    error_message = "Puertos o grupos de seguridad incorrectos."
  }

  # Infraestructura de computacion

  assert {
    condition = (
      tobool(one(aws_launch_template.web.network_interfaces).associate_public_ip_address) == false
    )

    error_message = "EC2 no debe tener IPv4 publica."
  }

  assert {
    condition = one(
      aws_launch_template.web.metadata_options
    ).http_tokens == "required"

    error_message = "IMDSv2 debe ser obligatorio."
  }

  assert {
    condition = (
      length(aws_launch_template.web.block_device_mappings) == 1 &&
      length(one(aws_launch_template.web.block_device_mappings).ebs) == 1 &&
      alltrue([
        for mapping in aws_launch_template.web.block_device_mappings :
        alltrue([
          for disk in mapping.ebs :
          tobool(disk.encrypted) == true &&
          disk.volume_type == "gp3" &&
          tobool(disk.delete_on_termination) == true &&
          disk.volume_size == var.root_volume_gib
        ])
      ])
    )
    error_message = "El volumen EBS debe ser gp3, cifrado y eliminable."
  }

  # Persistencia PostgreSQL

  assert {
    condition = (
      aws_db_instance.main.storage_encrypted &&
      !aws_db_instance.main.publicly_accessible
    )
    error_message = "RDS debe ser privado y cifrado."
  }

  assert {
    condition     = aws_db_instance.main.manage_master_user_password
    error_message = "RDS debe gestionar su secreto."
  }

  assert {
    condition = (
      aws_db_instance.main.engine == "postgres" &&
      aws_db_instance.main.storage_type == "gp3" &&
      !aws_db_instance.main.multi_az &&
      aws_db_instance.main.backup_retention_period == 1
    )
    error_message = "Configuracion de RDS fuera del diseno de laboratorio."
  }

  # Almacenamiento Amazon S3

  assert {
    condition = (
      length(aws_s3_bucket.static) == 0 &&
      length(data.aws_s3_bucket.static) == 1 &&
      local.s3_bucket_name == "rsn-cloud-123456789012-us-east-1"
    )
    error_message = "Academy debe consultar el bucket existente."
  }

  assert {
    condition = (
      aws_s3_bucket_public_access_block.static.block_public_acls &&
      aws_s3_bucket_public_access_block.static.block_public_policy &&
      aws_s3_bucket_public_access_block.static.ignore_public_acls &&
      aws_s3_bucket_public_access_block.static.restrict_public_buckets
    )
    error_message = "S3 debe bloquear el acceso publico."
  }

  assert {
    condition     = length(aws_s3_object.assets) == 2
    error_message = "Se esperan dos objetos estaticos."
  }

  assert {
    condition     = length(aws_vpc_endpoint.s3) == 1
    error_message = "Falta el Gateway Endpoint de S3."
  }

  assert {
    condition = (
      one(one(aws_s3_bucket_server_side_encryption_configuration.static.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256" &&
      one(aws_s3_bucket_versioning.static.versioning_configuration).status == "Enabled"
    )
    error_message = "S3 debe tener SSE-S3 y versionado habilitado."
  }

  # Balanceo de carga

  assert {
    condition = (
      aws_lb.main.load_balancer_type == "application" &&
      !aws_lb.main.internal &&
      aws_lb_target_group.web.target_type == "instance"
    )
    error_message = "Tipo de balanceador o Target Group incorrecto."
  }

  assert {
    condition = (
      aws_lb_listener.http.port == 80 &&
      aws_lb_listener.http.protocol == "HTTP"
    )
    error_message = "Listener HTTP incorrecto."
  }

  assert {
    condition = one(
      aws_lb_target_group.web.health_check
    ).path == "/health"

    error_message = "Health Check incorrecto."
  }

  # Escalabilidad

  assert {
    condition = (
      aws_autoscaling_group.web.min_size == 2 &&
      aws_autoscaling_group.web.desired_capacity == 2 &&
      aws_autoscaling_group.web.max_size == 4 &&
      aws_autoscaling_group.web.health_check_type == "ELB" &&
      aws_autoscaling_group.web.min_elb_capacity == 2
    )
    error_message = "Capacidad ASG fuera del diseno."
  }

  assert {
    condition = one(
      aws_autoscaling_policy.cpu.target_tracking_configuration
    ).target_value == 50

    error_message = "Objetivo de CPU incorrecto."
  }

  # Identidad y permisos AWS Academy

  assert {
    condition = (
      length(aws_iam_role.app) == 0 &&
      length(aws_iam_instance_profile.app) == 0 &&
      length(aws_iam_role_policy.app) == 0 &&
      length(data.aws_iam_role.lab) == 1 &&
      length(data.aws_iam_instance_profile.lab) == 1
    )
    error_message = "Se debe reutilizar IAM en modo Academy."
  }
}

# --------------------------------------------------
# 4. Prueba de modalidad IAM personalizada
# --------------------------------------------------

run "custom_role" {
  command = plan

  variables {
    use_existing_s3_bucket = false
    use_lab_role           = false
    enable_ssm             = true
  }

  assert {
    condition = (
      length(aws_iam_role.app) == 1 &&
      length(aws_iam_instance_profile.app) == 1 &&
      length(aws_iam_role_policy.app) == 1
    )
    error_message = "Falta el rol, perfil o politica personalizados."
  }

  assert {
    condition = (
      length(data.aws_iam_role.lab) == 0 &&
      length(data.aws_iam_instance_profile.lab) == 0
    )
    error_message = "No se debe reutilizar LabRole en modo personalizado."
  }

  assert {
    condition = (
      length(aws_s3_bucket.static) == 1 &&
      length(data.aws_s3_bucket.static) == 0 &&
      local.s3_bucket_name == "rsn-cloud-123456789012-us-east-1"
    )
    error_message = "La modalidad nativa debe crear el bucket."
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.ssm) == 1
    error_message = "Falta la asociacion de la politica SSM."
  }
}

# --------------------------------------------------
# 5. Escenario complementario: Academy sin Gateway Endpoint de S3
# --------------------------------------------------

run "academy_without_s3_endpoint" {
  command = plan

  variables {
    enable_s3_endpoint = false
  }

  assert {
    condition     = length(aws_vpc_endpoint.s3) == 0
    error_message = "No se debe crear el endpoint si esta deshabilitado."
  }

  assert {
    condition     = length(data.aws_iam_instance_profile.lab) == 1
    error_message = "Debe mantenerse el perfil IAM de Academy."
  }
}