# ==================================================
# RSN-Cloud - Auto Scaling Group
# ==================================================

# --------------------------------------------------
# 1. Creacion del Auto Scaling Group
# --------------------------------------------------

resource "aws_autoscaling_group" "web" {
  name = "RSN-ASG-Web"

  # Limites de capacidad
  min_size         = 2
  desired_capacity = 2
  max_size         = 4

  # Distribucion entre las subredes privadas
  vpc_zone_identifier = [
    for k in sort(keys(local.zones)) :
    aws_subnet.app[k].id
  ]

  # Registro automatico en el Target Group
  target_group_arns = [
    aws_lb_target_group.web.arn
  ]

  # Comprobaciones de disponibilidad
  health_check_type         = "ELB"
  health_check_grace_period = 600
  default_instance_warmup   = 180

  # Espera de la capacidad inicial
  wait_for_capacity_timeout = "25m"
  min_elb_capacity          = 2

  # Utilizacion del Launch Template
  launch_template {
    id      = aws_launch_template.web.id
    version = tostring(aws_launch_template.web.latest_version)
  }

  # Propagacion de etiquetas a las instancias EC2
  dynamic "tag" {
    for_each = merge(local.common_tags, {
      Name = "RSN-Web"
    })

    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  # Permitir que Auto Scaling gestione la capacidad
  lifecycle {
    ignore_changes = [
      desired_capacity
    ]
  }

  # Dependencias de red, balanceo y seguridad
  depends_on = [
    aws_lb_listener.http,
    aws_route.app_internet,
    aws_route_table_association.app,
    aws_vpc_security_group_ingress_rule.web_http,
    aws_vpc_security_group_egress_rule.web_outbound
  ]
}

# --------------------------------------------------
# 2. Politica de escalado dinamico Target Tracking
# --------------------------------------------------

resource "aws_autoscaling_policy" "cpu" {
  name                   = "RSN-Scaling-Policy"
  autoscaling_group_name = aws_autoscaling_group.web.name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }

    # Objetivo de utilizacion media de CPU
    target_value = 50
  }
}