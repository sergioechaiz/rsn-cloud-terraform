# ==================================================
# RSN-Cloud - Application Load Balancer
# ==================================================

# --------------------------------------------------
# 1. Creacion del Target Group
# --------------------------------------------------

resource "aws_lb_target_group" "web" {
  name        = "RSN-TG-Web"
  port        = 80
  protocol    = "HTTP"
  target_type = "instance"
  vpc_id      = aws_vpc.main.id

  # Tiempo de espera para retirar destinos
  deregistration_delay = 30

  # Comprobaciones de disponibilidad de la aplicacion
  health_check {
    protocol = "HTTP"
    path     = "/health"
    port     = "traffic-port"
    matcher  = "200"

    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = {
    Name = "RSN-TG-Web"
  }
}

# --------------------------------------------------
# 2. Creacion del Application Load Balancer
# --------------------------------------------------

resource "aws_lb" "main" {
  name               = "RSN-ALB"
  internal           = false
  load_balancer_type = "application"
  ip_address_type    = "ipv4"

  # Grupo de seguridad del balanceador
  security_groups = [
    aws_security_group.main["ALB"].id
  ]

  # Distribucion entre las dos subredes publicas
  subnets = [
    for k in sort(keys(local.zones)) :
    aws_subnet.public[k].id
  ]

  # Deshabilitado exclusivamente para el laboratorio
  enable_deletion_protection = false

  tags = {
    Name = "RSN-ALB"
  }

  # Dependencias explicitas de red y seguridad
  depends_on = [
    aws_route.public_internet,
    aws_route_table_association.public,
    aws_vpc_security_group_ingress_rule.alb_http,
    aws_vpc_security_group_egress_rule.alb_web
  ]
}

# --------------------------------------------------
# 3. Configuracion del Listener HTTP
# --------------------------------------------------

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn

  port     = 80
  protocol = "HTTP"

  # Reenvio de solicitudes al Target Group
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.web.arn
  }

  tags = {
    Name = "RSN-HTTP"
  }
}