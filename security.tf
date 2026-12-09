# ==================================================
# RSN-Cloud - Seguridad y control de comunicaciones
# ==================================================

# --------------------------------------------------
# 1. Definición de los grupos de seguridad
# --------------------------------------------------

locals {
  security_groups = {
    ALB = "Allow public HTTP access"
    Web = "Allow HTTP from ALB"
    RDS = "Allow PostgreSQL from application"
  }
}

# --------------------------------------------------
# 2. Creación de los Security Groups
# --------------------------------------------------

resource "aws_security_group" "main" {
  for_each = local.security_groups

  name        = "SG-${each.key}"
  description = each.value
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "SG-${each.key}"
  }
}

# --------------------------------------------------
# 3. Reglas de entrada (Ingress)
# --------------------------------------------------

# SG-ALB: permitir peticiones HTTP desde Internet

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.main["ALB"].id

  ip_protocol = "tcp"
  from_port   = 80
  to_port     = 80
  cidr_ipv4   = "0.0.0.0/0"
}

# SG-Web: permitir HTTP exclusivamente desde el ALB

resource "aws_vpc_security_group_ingress_rule" "web_http" {
  security_group_id = aws_security_group.main["Web"].id

  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.main["ALB"].id
}

# SG-RDS: permitir PostgreSQL desde la aplicacion

resource "aws_vpc_security_group_ingress_rule" "rds_postgres" {
  security_group_id = aws_security_group.main["RDS"].id

  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.main["Web"].id
}

# --------------------------------------------------
# 4. Reglas de salida (Egress)
# --------------------------------------------------

# SG-ALB: permitir conexiones hacia las instancias EC2

resource "aws_vpc_security_group_egress_rule" "alb_web" {
  security_group_id = aws_security_group.main["ALB"].id

  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.main["Web"].id
}

# SG-Web: permitir conexiones salientes

resource "aws_vpc_security_group_egress_rule" "web_outbound" {
  security_group_id = aws_security_group.main["Web"].id

  ip_protocol = "-1"
  cidr_ipv4   = "0.0.0.0/0"
}

# SG-RDS: sin reglas explicitas de salida.
# Las respuestas a conexiones autorizadas se permiten
# automaticamente por el comportamiento stateful.