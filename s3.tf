# ==================================================
# RSN-Cloud - Almacenamiento de objetos Amazon S3
# ==================================================

# --------------------------------------------------
# 1. Creacion del bucket privado
# --------------------------------------------------

# Modalidad normal: Terraform crea y administra el bucket.
resource "aws_s3_bucket" "static" {
  count         = var.use_existing_s3_bucket ? 0 : 1
  bucket        = "rsn-cloud-${var.account_id}-${local.region}"
  force_destroy = false

  tags = {
    Name = "RSN-Static"
  }
}

# Modalidad Academy: consultar el bucket creado por AWS CLI.
data "aws_s3_bucket" "static" {
  count  = var.use_existing_s3_bucket ? 1 : 0
  bucket = "rsn-cloud-${var.account_id}-${local.region}"

  lifecycle {
    postcondition {
      condition     = self.bucket_region == local.region
      error_message = "El bucket S3 no pertenece a la region prevista."
    }
  }
}

# Referencias comunes. Solo se evalua la rama seleccionada.
locals {
  s3_bucket_name = var.use_existing_s3_bucket ? data.aws_s3_bucket.static[0].bucket : aws_s3_bucket.static[0].bucket
  s3_bucket_arn  = var.use_existing_s3_bucket ? data.aws_s3_bucket.static[0].arn : aws_s3_bucket.static[0].arn
}

# --------------------------------------------------
# 2. Bloqueo del acceso publico
# --------------------------------------------------

resource "aws_s3_bucket_public_access_block" "static" {
  bucket = local.s3_bucket_name

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# --------------------------------------------------
# 3. Propiedad de los objetos y desactivacion de ACL
# --------------------------------------------------

resource "aws_s3_bucket_ownership_controls" "static" {
  bucket = local.s3_bucket_name

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# --------------------------------------------------
# 4. Cifrado de los objetos en reposo
# SSE-S3 mediante claves administradas por Amazon S3
# --------------------------------------------------

resource "aws_s3_bucket_server_side_encryption_configuration" "static" {
  bucket = local.s3_bucket_name

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# --------------------------------------------------
# 5. Habilitacion del versionado
# --------------------------------------------------

resource "aws_s3_bucket_versioning" "static" {
  bucket = local.s3_bucket_name

  versioning_configuration {
    status = "Enabled"
  }
}

# --------------------------------------------------
# 6. Gestion del ciclo de vida de los objetos
# Eliminar versiones no actuales tras siete dias
# --------------------------------------------------

resource "aws_s3_bucket_lifecycle_configuration" "static" {
  bucket = local.s3_bucket_name

  rule {
    id     = "expire-noncurrent"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 7
    }
  }

  depends_on = [
    aws_s3_bucket_versioning.static
  ]
}

# --------------------------------------------------
# 7. Politica de acceso al bucket
# --------------------------------------------------

resource "aws_s3_bucket_policy" "static" {
  bucket = local.s3_bucket_name

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        # Denegar solicitudes sin transporte seguro
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"

        Resource = [
          local.s3_bucket_arn,
          "${local.s3_bucket_arn}/*"
        ]

        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      },
      {
        # Autorizar la lectura al rol de aplicacion
        Sid    = "AllowAppRead"
        Effect = "Allow"

        Principal = {
          AWS = local.app_role_arn
        }

        Action   = "s3:GetObject"
        Resource = "${local.s3_bucket_arn}/static/*"
      }
    ]
  })

  depends_on = [
    aws_s3_bucket_public_access_block.static
  ]
}

# --------------------------------------------------
# 8. Carga de recursos estaticos de la aplicacion
# --------------------------------------------------

resource "aws_s3_object" "assets" {
  for_each = {
    "static/health.txt" = "text/plain"
    "static/style.css"  = "text/css"
  }

  bucket       = local.s3_bucket_name
  key          = each.key
  source       = "${path.module}/app/${each.key}"
  source_hash  = filemd5("${path.module}/app/${each.key}")
  content_type = each.value

  server_side_encryption = "AES256"

  depends_on = [
    aws_s3_bucket_versioning.static,
    aws_s3_bucket_server_side_encryption_configuration.static
  ]
}

# --------------------------------------------------
# 9. Gateway VPC Endpoint de Amazon S3
# Asociacion a la tabla de rutas de aplicacion
# --------------------------------------------------

resource "aws_vpc_endpoint" "s3" {
  count = var.enable_s3_endpoint ? 1 : 0

  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${local.region}.s3"
  vpc_endpoint_type = "Gateway"

  route_table_ids = [
    aws_route_table.app.id
  ]

  tags = {
    Name = "RSN-S3-Endpoint"
  }
}