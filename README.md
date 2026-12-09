
# RSN-Cloud — UD01 IaC

![Terraform](https://img.shields.io/badge/Terraform-IaC-844FBA)
![AWS](https://img.shields.io/badge/AWS-Academy-FF9900)
![Region](https://img.shields.io/badge/Region-us--east--1-blue)
![Git](https://img.shields.io/badge/Git-Version_Control-F05032)

## 1. Descripción del proyecto

Proyecto de laboratorio orientado al diseño, automatización y
despliegue de una infraestructura cloud de tres capas en AWS,
mediante Infrastructure as Code (IaC) y Terraform.

La infraestructura contempla los siguientes servicios:

- Amazon VPC.
- Amazon EC2.
- Amazon EC2 Auto Scaling.
- Application Load Balancer (ALB).
- Amazon RDS.
- Amazon S3.
- AWS Secrets Manager.
- AWS Identity and Access Management (IAM).

El despliegue se realizará en un entorno AWS Academy,
utilizando la región `us-east-1`.

## 2. Requisitos previos

| Herramienta | Requisito |
|---|---|
| AWS CLI | Versión 2 |
| Terraform | >= 1.7 y < 2.0 |
| Git | Control de versiones |
| PowerShell | Terminal de ejecución |
| Visual Studio Code | Entorno de desarrollo |
| AWS Academy | Credenciales válidas |
| Infracost | Estimación de costes |

Antes del despliegue, verificar los permisos disponibles
para EC2, ASG, RDS, Secrets Manager, S3, ELB e IAM/PassRole.

## 3. Procedimiento de despliegue

### 3.1. Verificación del entorno AWS

```powershell
aws sts get-caller-identity --profile academy
aws configure list --profile academy
aws configure get region --profile academy
```

Comprobar la identidad, cuenta, credenciales y región.

### 3.2. Preparación de las variables

Crear o editar directamente el archivo `terraform.tfvars`
en el directorio raíz del proyecto.

```powershell
code terraform.tfvars
```

Configurar las variables del entorno AWS Academy con
los siguientes valores de referencia:

```hcl
account_id           = "INTRODUCIR_ACCOUNT_ID"
aws_profile          = "academy"

use_existing_s3_bucket = true
use_lab_role         = true
lab_role_name        = "LabRole"
lab_instance_profile = "LabInstanceProfile"

instance_type        = "t3.micro"
ami_id               = null
root_volume_gib      = 8
detailed_monitoring  = true

db_instance_class    = "db.t3.micro"
postgres_version     = "16"

enable_s3_endpoint   = true
enable_ssm           = false
```

Obtener el identificador de la cuenta AWS activa:

```powershell
aws sts get-caller-identity --profile academy --query Account --output text
```

Introducir el identificador obtenido en `account_id`.

El archivo `terraform.tfvars` permanecerá excluido
del repositorio mediante las reglas de `.gitignore`.

### 3.3. Inicialización, preparación y validación

Inicializar Terraform, ejecutar las comprobaciones
preventivas del entorno y validar la configuración
declarativa de la infraestructura.

```powershell
terraform init

.\scripts\Prepare.ps1

terraform fmt -recursive

terraform validate

terraform test -filter='tests\infrastructure.tftest.hcl'
```

Las pruebas utilizarán únicamente proveedores simulados
(mock providers) y command = plan.

Si alguna comprobación finaliza con errores, deberá
resolverse antes de continuar con el procedimiento
de despliegue.

Antes del plan, y solo en modo `use_existing_s3_bucket = true`,
preparar el bucket dedicado al proyecto:

```powershell
.\scripts\Initialize-LabBucket.ps1 -CreateIfMissing
```

`Prepare.ps1` verifica una cuenta Academy sin recursos del proyecto.
El script `Initialize-LabBucket.ps1 -CreateIfMissing` crea el bucket
privado dedicado y lo etiqueta; si ya existe, comprueba su propietario,
region y etiqueta de proyecto. Terraform administra su configuracion,
objetos y seguridad sin consultar Object Lock. Si se reintenta un plan
antes de aplicar, reutilizar el bucket preparado sin repetir el preflight
que exige ausencia de recursos. En modo nativo
(`use_existing_s3_bucket = false`), Terraform crea S3; no se ejecutan los
scripts Academy de creacion o eliminacion del bucket. El modo nativo
requiere permisos AWS suficientes y un preflight apropiado. No cambiar
la modalidad con infraestructura activa sin una migracion de estado.

### 3.4. Planificación de la infraestructura

```powershell
terraform plan '-input=false' '-out=rsn.tfplan'
terraform show rsn.tfplan
```

Revisar los recursos y cambios previstos antes del despliegue.

### 3.5. Estimación de costes

Realizar una estimación económica mediante:

- Infracost.
- AWS Pricing Calculator.

https://calculator.aws/

Verificar el consumo previsto de los créditos educativos.
En modo Academy, el bucket externo debe incluirse manualmente en la
estimacion S3 (almacenamiento, solicitudes y transferencia aplicables),
pues Infracost puede no valorarlo como recurso gestionado de Terraform.

### 3.6. Despliegue de la infraestructura

```powershell
terraform apply rsn.tfplan
terraform output
```

### 3.7. Verificación funcional

- Acceder a la URL proporcionada por `alb_url`.
- Comprobar el endpoint `/health`.
- Comprobar el endpoint `/api/status`.
- Ejecutar el script de verificación, una vez creado.

```powershell
.\scripts\Verify.ps1
```

Registrar las evidencias del funcionamiento, escalado
automático y reemplazo de instancias.

## 4. Seguridad

Se aplicarán las siguientes buenas prácticas:

- No versionar credenciales ni secretos.
- No versionar archivos de estado de Terraform.
- No publicar planes de ejecución.
- Mantener las claves privadas fuera del repositorio.
- Conservar el archivo `.terraform.lock.hcl`.
- Gestionar la contraseña de RDS mediante AWS Secrets Manager.
- Verificar los permisos efectivos del rol LabRole.

El modo AWS Academy reutilizará LabRole sin modificarlo.

Si una operación no está permitida, se deberá detener
el procedimiento y documentar la limitación, sin eludir
las restricciones de seguridad del entorno.

## 5. Eliminación de la infraestructura

> ADVERTENCIA: este procedimiento está destinado exclusivamente
> a los recursos y datos del entorno de laboratorio.

En modo AWS Academy, conservar el bucket externo durante todo el destroy.
Terraform elimina los objetos y configuraciones que administra; despues,
el script Remove-LabBucket elimina las versiones y marcadores residuales
junto con el bucket. En modo nativo, vaciar el bucket versionado antes del
destroy con las credenciales de su cuenta y verificar su contenido; si
quedan versiones o marcadores, el bucket no se eliminara hasta vaciarlo.

```powershell
terraform plan '-destroy' '-input=false' '-out=destroy.tfplan'
terraform show destroy.tfplan
terraform apply destroy.tfplan
```

En modo Academy, tras un destroy satisfactorio y antes de dar por
finalizada la limpieza, eliminar el bucket externo y sus posibles versiones
residuales con el script dedicado:

```powershell
.\scripts\Remove-LabBucket.ps1
```

Una vez finalizado el procedimiento:

- Verificar que no quedan recursos facturables.
- Comprobar la eliminación de las instancias EC2.
- Comprobar la eliminación de RDS.
- Comprobar la eliminación del balanceador de carga.
- Comprobar la eliminación de los NAT Gateway.
- Comprobar la eliminación de los buckets del laboratorio.
- Revisar los recursos y costes residuales.

Conservar el estado de Terraform hasta completar y verificar
la eliminación de toda la infraestructura.

En este laboratorio, RDS se eliminará sin snapshot final.

## 6. Autor

**Sergio Echaiz Gamboa**

- Proyecto: RSN-Cloud.
- Unidad didáctica: UD01 — Infrastructure as Code.
- Curso académico: 2026/2027.
- Entorno: AWS Academy.
- Región: us-east-1.