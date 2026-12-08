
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

Ejecutar el script de preparación, una vez creado:

```powershell
.\scripts\Prepare.ps1
```

Alternativamente:

```powershell
Copy-Item terraform.tfvars.example terraform.tfvars
```

Completar los valores de la cuenta y las opciones autorizadas.

### 3.3. Inicialización y validación

```powershell
terraform init
terraform fmt -recursive
terraform validate
terraform test
```

Las pruebas utilizarán únicamente proveedores simulados
(mock providers) y command = plan.

### 3.4. Planificación de la infraestructura

```powershell
terraform plan -out=rsn.tfplan
terraform show rsn.tfplan
```

Revisar los recursos y cambios previstos antes del despliegue.

### 3.5. Estimación de costes

Realizar una estimación económica mediante:

- Infracost.
- AWS Pricing Calculator.

https://calculator.aws/

Verificar el consumo previsto de los créditos educativos.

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

Antes de eliminar la infraestructura, comprobar el nombre
del bucket S3 y eliminar sus objetos, versiones y marcadores
de eliminación, cuando corresponda.

```powershell
terraform plan -destroy -out=destroy.tfplan
terraform show destroy.tfplan
terraform apply destroy.tfplan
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