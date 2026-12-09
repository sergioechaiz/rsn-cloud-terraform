# ==================================================
# RSN-Cloud - Preparacion y validacion del entorno
# ==================================================

$ErrorActionPreference = 'Stop'

# Verificar ejecutables antes de comenzar.
Get-Command aws, terraform -ErrorAction Stop | Out-Null

# --------------------------------------------------
# 1. Configuracion del entorno AWS
# --------------------------------------------------

$env:AWS_PROFILE = 'academy'
$env:AWS_REGION = 'us-east-1'
$env:AWS_DEFAULT_REGION = 'us-east-1'
$env:AWS_PAGER = ''

$root = Split-Path -Parent $PSScriptRoot

$tfvarsPath = Join-Path $root 'terraform.tfvars'
$statePath  = Join-Path $root 'terraform.tfstate'

# Archivos locales necesarios para file(), filemd5() y templatefile().
$requiredFiles = @(
    'app/app.py',
    'app/requirements.txt',
    'app/templates/index.html',
    'app/static/health.txt',
    'app/static/style.css',
    'templates/user-data.sh.tftpl'
)
foreach ($file in $requiredFiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $root $file) -PathType Leaf)) {
        throw "Falta el archivo requerido: $file"
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $root '.terraform.lock.hcl'))) {
    throw 'Ejecuta terraform init desde la raiz del proyecto.'
}

# --------------------------------------------------
# 2. Funciones auxiliares
# --------------------------------------------------

function Aws-Text {
    param([string[]]$Arguments)

    $result = & aws @Arguments `
        --profile $env:AWS_PROFILE `
        --region $env:AWS_REGION

    if ($LASTEXITCODE -ne 0) {
        throw "AWS CLI ha fallado: $($Arguments -join ' ')"
    }

    return ($result -join "`n").Trim()
}

function Assert-Absent {
    param(
        [string]$Resource,
        [string[]]$Arguments
    )

    $count = Aws-Text -Arguments $Arguments

    if ($count -ne '0') {
        throw "Recurso existente o resultado inesperado: $Resource"
    }

    Write-Host "[OK] No se ha encontrado $Resource" `
        -ForegroundColor Green
}

# --------------------------------------------------
# 3. Comprobacion de terraform.tfvars
# --------------------------------------------------

if (-not (Test-Path -LiteralPath $tfvarsPath)) {
    throw 'No existe terraform.tfvars. Configuralo manualmente.'
}

$content = Get-Content -LiteralPath $tfvarsPath -Raw

$accountMatches = [regex]::Matches(
    $content,
    '(?m)^[ \t]*account_id[ \t]*=[ \t]*"([0-9]{12})"[ \t]*(?:#.*)?\r?$'
)

if ($accountMatches.Count -ne 1) {
    throw 'account_id no es valido o aparece varias veces.'
}

$configuredAccount = $accountMatches[0].Groups[1].Value

if ($content -notmatch '(?m)^[ \t]*aws_profile[ \t]*=[ \t]*"academy"[ \t]*(?:#.*)?\r?$') {
    throw 'El perfil configurado debe ser academy.'
}

# Este preflight es para el modo AWS Academy, no para el modo IAM personalizado.
if ($content -notmatch '(?m)^[ \t]*use_lab_role[ \t]*=[ \t]*true[ \t]*(?:#.*)?\r?$') {
    throw 'Para este laboratorio use_lab_role debe ser true.'
}
if ($content -notmatch '(?m)^[ \t]*lab_role_name[ \t]*=[ \t]*"LabRole"[ \t]*(?:#.*)?\r?$' -or
    $content -notmatch '(?m)^[ \t]*lab_instance_profile[ \t]*=[ \t]*"LabInstanceProfile"[ \t]*(?:#.*)?\r?$') {
    throw 'Revisa LabRole y LabInstanceProfile en terraform.tfvars.'
}

Write-Host '[OK] terraform.tfvars localizado' `
    -ForegroundColor Green

# --------------------------------------------------
# 4. Verificacion de la cuenta AWS
# --------------------------------------------------

$account = Aws-Text -Arguments @(
    'sts',
    'get-caller-identity',
    '--query', 'Account',
    '--output', 'text'
)

if ($account -notmatch '^\d{12}$') {
    throw 'No se ha obtenido una cuenta AWS valida.'
}

if ($account -ne $configuredAccount) {
    throw 'La cuenta AWS activa no coincide con terraform.tfvars.'
}

Write-Host "Cuenta AWS detectada: $account"
Write-Host "Perfil: $env:AWS_PROFILE"
Write-Host "Region: $env:AWS_REGION"

if ((Read-Host 'Confirma la cuenta escribiendo sus 12 digitos') -ne $account) {
    throw 'Cuenta AWS no confirmada.'
}

Write-Host '[OK] Cuenta AWS verificada' `
    -ForegroundColor Green

# --------------------------------------------------
# 5. Comprobacion del estado local de Terraform
# Solo para un despliegue inicial o reconstruccion
# --------------------------------------------------

$workspace = & terraform "-chdir=$root" workspace show

if ($LASTEXITCODE -ne 0) {
    throw 'No se ha podido comprobar el workspace.'
}

if (($workspace -join '').Trim() -ne 'default') {
    throw 'Este procedimiento requiere el workspace default.'
}

if (Test-Path -LiteralPath $statePath) {

    $state = Get-Content -LiteralPath $statePath -Raw |
        ConvertFrom-Json

    if ($null -eq $state -or
        $null -eq $state.PSObject.Properties['resources']) {
        throw 'El estado existente no se reconoce. Revisalo.'
    }

    $managed = @(
        $state.resources |
            Where-Object { $_.mode -eq 'managed' }
    )

    if ($managed.Count -gt 0) {
        throw 'Existe estado con recursos gestionados. Revisalo.'
    }

    Write-Host '[OK] Estado sin recursos gestionados' `
        -ForegroundColor Green

} else {

    Write-Host '[OK] No existe estado local previo' `
        -ForegroundColor Green
}

# --------------------------------------------------
# 6. Comprobacion de IAM y recursos preexistentes
# --------------------------------------------------

$role = Aws-Text -Arguments @(
    'iam', 'get-role', '--role-name', 'LabRole',
    '--query', 'Role.RoleName', '--output', 'text'
)
$profileRole = Aws-Text -Arguments @(
    'iam', 'get-instance-profile', '--instance-profile-name', 'LabInstanceProfile',
    '--query', 'InstanceProfile.Roles[0].RoleName', '--output', 'text'
)
if ($role -ne 'LabRole' -or $profileRole -ne 'LabRole') {
    throw 'El rol o el perfil IAM no coincide con lo esperado.'
}
Write-Host '[OK] LabRole y LabInstanceProfile verificados' -ForegroundColor Green

Assert-Absent -Resource 'VPC RSN-Net' -Arguments @(
    'ec2', 'describe-vpcs',
    '--filters', 'Name=tag:Name,Values=RSN-Net',
    '--query', 'length(Vpcs)',
    '--output', 'json'
)

Assert-Absent -Resource 'ALB RSN-ALB' -Arguments @(
    'elbv2', 'describe-load-balancers',
    '--query', "length(LoadBalancers[?LoadBalancerName=='RSN-ALB'])",
    '--output', 'json'
)

Assert-Absent -Resource 'RDS rsn-db' -Arguments @(
    'rds', 'describe-db-instances',
    '--query', "length(DBInstances[?DBInstanceIdentifier=='rsn-db'])",
    '--output', 'json'
)

Assert-Absent -Resource 'ASG RSN-ASG-Web' -Arguments @(
    'autoscaling', 'describe-auto-scaling-groups',
    '--auto-scaling-group-names', 'RSN-ASG-Web',
    '--query', 'length(AutoScalingGroups)',
    '--output', 'json'
)

Assert-Absent -Resource 'Target Group RSN-TG-Web' -Arguments @(
    'elbv2', 'describe-target-groups',
    '--query', "length(TargetGroups[?TargetGroupName=='RSN-TG-Web'])",
    '--output', 'json'
)

Assert-Absent -Resource 'DB Subnet Group rsn-db-subnets' -Arguments @(
    'rds', 'describe-db-subnet-groups',
    '--query', "length(DBSubnetGroups[?DBSubnetGroupName=='rsn-db-subnets'])",
    '--output', 'json'
)

$bucket = "rsn-cloud-$account-$env:AWS_REGION"

Assert-Absent -Resource "Bucket $bucket" -Arguments @(
    's3api', 'list-buckets',
    '--query', "length(Buckets[?Name=='$bucket'])",
    '--output', 'json'
)

# --------------------------------------------------
# 7. Resultado de la preparacion
# --------------------------------------------------

Write-Host ''
Write-Host '============================================'
Write-Host ' PREPARACION DEL ENTORNO COMPLETADA'
Write-Host '============================================'

Write-Host 'Cuenta, campos de variables, IAM y recursos principales comprobados.'
Write-Host 'terraform.tfvars no ha sido modificado.'
Write-Host 'No se han creado recursos en AWS.'
Write-Host 'Continua con la validacion y las pruebas.'