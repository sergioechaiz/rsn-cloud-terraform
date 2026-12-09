# ==================================================
# RSN-Cloud - Configuración de Terraform y proveedor AWS
# ==================================================

terraform {

  # Versiones compatibles de Terraform
  required_version = ">= 1.7.0, < 2.0.0"

  # Proveedores necesarios para la infraestructura
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# ==================================================
# Configuración del proveedor AWS
# ==================================================

provider "aws" {

  # Región de despliegue
  region = "us-east-1"

  # Perfil de autenticación de AWS CLI
  profile = var.aws_profile

  # Cuenta AWS autorizada para el despliegue
  allowed_account_ids = [var.account_id]

  # Etiquetas comunes de los recursos compatibles
  default_tags {
    tags = local.common_tags
  }
}