# ==================================================
# RSN-Cloud - Valores locales y configuración común
# ==================================================

locals {

  # Región de despliegue de la infraestructura
  region = "us-east-1"

  # ------------------------------------------------
  # Zonas de disponibilidad y direccionamiento IP
  # ------------------------------------------------

  zones = {

    A = {
      az          = "us-east-1a"
      public_cidr = "10.20.1.0/24"
      app_cidr    = "10.20.11.0/24"
      db_cidr     = "10.20.21.0/24"
    }

    B = {
      az          = "us-east-1b"
      public_cidr = "10.20.2.0/24"
      app_cidr    = "10.20.12.0/24"
      db_cidr     = "10.20.22.0/24"
    }
  }

  # ------------------------------------------------
  # Etiquetas comunes de los recursos AWS
  # ------------------------------------------------

  common_tags = {
    Project     = "RSN-Cloud"
    Environment = "Development"
    ManagedBy   = "Terraform"
    Course      = "RSN"
    Unit        = "UD01"
  }
}