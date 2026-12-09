# ==================================================
# RSN-Cloud - Identidad, permisos y acceso IAM
# ==================================================

# --------------------------------------------------
# 1. Modalidad AWS Academy
# Reutilizacion del rol y perfil existentes
# --------------------------------------------------

data "aws_iam_role" "lab" {
  count = var.use_lab_role ? 1 : 0
  name  = var.lab_role_name
}

data "aws_iam_instance_profile" "lab" {
  count = var.use_lab_role ? 1 : 0
  name  = var.lab_instance_profile

  # Verificar que el perfil contiene el rol autorizado
  lifecycle {
    postcondition {
      condition     = self.role_name == var.lab_role_name
      error_message = "El perfil IAM no contiene el rol esperado."
    }
  }
}

# --------------------------------------------------
# 2. Modalidad personalizada
# Solo para cuentas con permisos IAM suficientes
# --------------------------------------------------

resource "aws_iam_role" "app" {
  count = var.use_lab_role ? 0 : 1
  name  = "RSN-AppRole"

  # Politica de confianza: permite a EC2 asumir el rol
  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [{
      Effect = "Allow"

      Principal = {
        Service = "ec2.amazonaws.com"
      }

      Action = "sts:AssumeRole"
    }]
  })
}

# --------------------------------------------------
# 3. Creacion del perfil de instancia personalizado
# --------------------------------------------------

resource "aws_iam_instance_profile" "app" {
  count = var.use_lab_role ? 0 : 1

  name = "RSN-AppProfile"
  role = aws_iam_role.app[0].name
}

# --------------------------------------------------
# 4. Seleccion dinamica del rol y perfil de instancia
# --------------------------------------------------

locals {
  app_role_arn = var.use_lab_role ? (
    data.aws_iam_role.lab[0].arn
  ) : aws_iam_role.app[0].arn

  app_profile = var.use_lab_role ? (
    data.aws_iam_instance_profile.lab[0].name
  ) : aws_iam_instance_profile.app[0].name

  # Politica de acceso especifica de RSN-Cloud
  app_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "ReadStatic"
        Effect = "Allow"

        Action = [
          "s3:GetObject"
        ]

        Resource = "${aws_s3_bucket.static.arn}/static/*"
      },
      {
        Sid    = "ReadDatabaseSecret"
        Effect = "Allow"

        Action = [
          "secretsmanager:GetSecretValue"
        ]

        Resource = aws_db_instance.main.master_user_secret[0].secret_arn
      }
    ]
  })
}

# --------------------------------------------------
# 5. Politica inline de acceso a S3 y Secrets Manager
# Solo se adjunta al rol personalizado
# --------------------------------------------------

resource "aws_iam_role_policy" "app" {
  count = var.use_lab_role ? 0 : 1

  name   = "RSN-AppAccess"
  role   = aws_iam_role.app[0].name
  policy = local.app_policy
}

# --------------------------------------------------
# 6. Integracion opcional con AWS Systems Manager
# --------------------------------------------------

resource "aws_iam_role_policy_attachment" "ssm" {
  count = !var.use_lab_role && var.enable_ssm ? 1 : 0

  role       = aws_iam_role.app[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}