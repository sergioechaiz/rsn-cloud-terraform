# ==================================================
# RSN-Cloud - Capa de persistencia Amazon RDS
# ==================================================

# --------------------------------------------------
# 1. DB Subnet Group
# Subredes privadas de persistencia en dos AZ
# --------------------------------------------------

resource "aws_db_subnet_group" "main" {
  name = "rsn-db-subnets"

  subnet_ids = [
    for k in sort(keys(local.zones)) : aws_subnet.db[k].id
  ]

  tags = {
    Name = "rsn-db-subnets"
  }
}

# --------------------------------------------------
# 2. Instancia Amazon RDS PostgreSQL
# --------------------------------------------------

resource "aws_db_instance" "main" {

  # Identificacion y motor de base de datos
  identifier               = "rsn-db"
  engine                   = "postgres"
  engine_version           = var.postgres_version
  engine_lifecycle_support = "open-source-rds-extended-support-disabled"

  # Capacidad de procesamiento y almacenamiento
  instance_class    = var.db_instance_class
  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  # Base de datos y gestion de credenciales
  db_name                     = "rsnapp"
  username                    = "rsnadmin"
  manage_master_user_password = true
  port                        = 5432

  # Configuracion de red y seguridad
  db_subnet_group_name = aws_db_subnet_group.main.name

  vpc_security_group_ids = [
    aws_security_group.main["RDS"].id
  ]

  publicly_accessible = false

  # Disponibilidad y ubicacion
  multi_az          = false
  availability_zone = local.zones["A"].az

  # Copias de seguridad y mantenimiento
  backup_retention_period    = 1
  auto_minor_version_upgrade = true
  copy_tags_to_snapshot      = true

  # Politica de eliminacion
  # Exclusivamente para el laboratorio AWS Academy
  deletion_protection      = false
  skip_final_snapshot      = true
  delete_automated_backups = true

  tags = {
    Name = "rsn-db"
  }

  # Dependencias explicitas de red y seguridad
  depends_on = [
    aws_route_table_association.db,
    aws_vpc_security_group_ingress_rule.rds_postgres
  ]
}