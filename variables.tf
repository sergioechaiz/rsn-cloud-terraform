# ==================================================
# RSN-Cloud - Variables de entrada del proyecto
# ==================================================

# --------------------------------------------------
# Configuración de la cuenta y autenticación AWS
# --------------------------------------------------

variable "account_id" {
  description = "Identificador de la cuenta AWS autorizada."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "Indica una cuenta AWS de 12 dígitos."
  }
}

variable "aws_profile" {
  description = "Perfil de autenticación configurado en AWS CLI."
  type        = string
  default     = "academy"
}

# --------------------------------------------------
# Configuración de Amazon EC2
# --------------------------------------------------

variable "instance_type" {
  description = "Tipo de instancia EC2 de la aplicación."
  type        = string
  default     = "t3.micro"
}

variable "ami_id" {
  description = "AMI oficial AL2023 x86_64; null busca una reciente."
  type        = string
  default     = null
}

variable "root_volume_gib" {
  description = "Tamaño del volumen raíz EBS en GiB."
  type        = number
  default     = 8

  validation {
    condition     = var.root_volume_gib >= 8
    error_message = "El volumen debe tener al menos 8 GiB."
  }
}

variable "detailed_monitoring" {
  description = "Habilita la monitorización detallada de EC2."
  type        = bool
  default     = true
}

# --------------------------------------------------
# Configuración de Amazon RDS
# --------------------------------------------------

variable "db_instance_class" {
  description = "Clase de instancia de Amazon RDS."
  type        = string
  default     = "db.t3.micro"
}

variable "postgres_version" {
  description = "Versión del motor PostgreSQL."
  type        = string
  default     = "16"
}

# --------------------------------------------------
# Configuración de identidad y acceso IAM
# --------------------------------------------------

variable "use_lab_role" {
  description = "Utiliza el rol existente de AWS Academy."
  type        = bool
  default     = true
}

variable "lab_role_name" {
  description = "Nombre del rol IAM de AWS Academy."
  type        = string
  default     = "LabRole"
}

variable "lab_instance_profile" {
  description = "Perfil de instancia asociado al rol del laboratorio."
  type        = string
  default     = "LabInstanceProfile"
}

# --------------------------------------------------
# Funcionalidades complementarias
# --------------------------------------------------

variable "enable_s3_endpoint" {
  description = "Habilita el Gateway Endpoint de Amazon S3."
  type        = bool
  default     = true
}

variable "enable_ssm" {
  description = "Habilita la funcionalidad de Systems Manager."
  type        = bool
  default     = false
}

# Modalidad S3: en Academy se prepara el bucket mediante AWS CLI.
variable "use_existing_s3_bucket" {
  description = "Reutiliza el bucket existente de RSN-Cloud cuando el laboratorio restringe Object Lock."
  type        = bool
  default     = true
}
