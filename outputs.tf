# ==================================================
# RSN-Cloud - Valores de salida de Terraform
# ==================================================

# --------------------------------------------------
# 1. Infraestructura de red
# --------------------------------------------------

output "vpc_id" {
  description = "Identificador de la VPC RSN-Net."
  value       = aws_vpc.main.id
}

output "nat_id" {
  description = "Identificador del NAT Gateway."
  value       = aws_nat_gateway.main.id
}

output "nat_eip" {
  description = "Direccion IPv4 publica del NAT Gateway."
  value       = aws_eip.nat.public_ip
}

# --------------------------------------------------
# 2. Balanceo de carga y escalabilidad
# --------------------------------------------------

output "alb_url" {
  description = "URL publica de acceso a RSN-Cloud."
  value       = "http://${aws_lb.main.dns_name}"
}

output "target_group_arn" {
  description = "ARN del Target Group de aplicacion."
  value       = aws_lb_target_group.web.arn
}

output "asg_name" {
  description = "Nombre del Auto Scaling Group."
  value       = aws_autoscaling_group.web.name
}

# --------------------------------------------------
# 3. Almacenamiento y persistencia
# --------------------------------------------------

output "bucket_name" {
  description = "Nombre del bucket privado de Amazon S3."
  value       = aws_s3_bucket.static.bucket
}

output "rds_endpoint" {
  description = "Endpoint de PostgreSQL, incluyendo el puerto."
  value       = aws_db_instance.main.endpoint
}

# --------------------------------------------------
# 4. Infraestructura de computacion
# --------------------------------------------------

output "ami_id" {
  description = "Identificador de la AMI seleccionada."
  value       = data.aws_ami.al2023.id
}

# --------------------------------------------------
# 5. Identidad y permisos
# --------------------------------------------------

output "app_policy_json" {
  description = "Politica IAM propuesta; solo adjunta al rol personalizado."
  value       = local.app_policy
}

# --------------------------------------------------
# 6. Inventario complementario
# --------------------------------------------------

output "aws_region" {
  description = "Region de despliegue."
  value       = local.region
}

output "subnet_ids" {
  description = "Identificadores de las subredes por capa y zona."
  value = {
    public = { for k, s in aws_subnet.public : k => s.id }
    app    = { for k, s in aws_subnet.app : k => s.id }
    db     = { for k, s in aws_subnet.db : k => s.id }
  }
}

output "security_group_ids" {
  description = "Identificadores de los grupos de seguridad."
  value       = { for k, sg in aws_security_group.main : k => sg.id }
}

output "launch_template_id" {
  description = "Identificador del Launch Template."
  value       = aws_launch_template.web.id
}

output "s3_endpoint_id" {
  description = "Identificador del Gateway Endpoint, si esta habilitado."
  value       = one(aws_vpc_endpoint.s3[*].id)
}

output "app_instance_profile" {
  description = "Perfil IAM seleccionado para las instancias EC2."
  value       = local.app_profile
}