# ==================================================
# RSN-Cloud - Verificacion automatizada
# ==================================================

param(
    [ValidateRange(12, 60)]
    [int]$Requests = 12
)

$ErrorActionPreference = 'Stop'

# --------------------------------------------------
# 1. Configuracion del entorno AWS
# --------------------------------------------------

$env:AWS_PROFILE = 'academy'
$env:AWS_REGION = 'us-east-1'
$env:AWS_DEFAULT_REGION = 'us-east-1'
$env:AWS_PAGER = ''

$root = Split-Path -Parent $PSScriptRoot

# --------------------------------------------------
# 2. Funciones auxiliares
# --------------------------------------------------

function Tf-Out {

    param([string]$Name)

    $value = & terraform "-chdir=$root" output -raw $Name

    if ($LASTEXITCODE -ne 0) {

        throw "Output $Name no disponible."
    }

    $value = ($value -join '').Trim()

    if ([string]::IsNullOrWhiteSpace($value)) {

        throw "Output $Name sin contenido."
    }

    return $value
}

function Aws-Json {

    param([string[]]$Arguments)

    $result = & aws @Arguments `
        --profile $env:AWS_PROFILE `
        --region $env:AWS_REGION `
        --output json

    if ($LASTEXITCODE -ne 0) {

        throw "AWS CLI ha fallado: $($Arguments -join ' ')"
    }

    return (($result -join "`n") | ConvertFrom-Json)
}

# --------------------------------------------------
# 3. Recuperacion de Terraform Outputs
# --------------------------------------------------

$url = Tf-Out 'alb_url'
$tg  = Tf-Out 'target_group_arn'
$asg = Tf-Out 'asg_name'

Write-Host "ALB: $url"
Write-Host "ASG: $asg"

# --------------------------------------------------
# 4. Verificacion de la cuenta AWS
# --------------------------------------------------

$identity = Aws-Json -Arguments @(
    'sts', 'get-caller-identity'
)

$account = $identity.Account

if ($account -notmatch '^\d{12}$') {

    throw 'No se ha podido verificar la cuenta AWS.'
}

if ($asg -ne 'RSN-ASG-Web') {

    throw 'Auto Scaling Group inesperado.'
}

if ($tg -notlike "arn:aws:elasticloadbalancing:us-east-1:${account}:targetgroup/*") {

    throw 'El Target Group no corresponde a la cuenta activa.'
}

Write-Host '[OK] Cuenta AWS verificada' `
    -ForegroundColor Green

# --------------------------------------------------
# 5. Comprobacion de Auto Scaling Group
# --------------------------------------------------

$asgResult = Aws-Json -Arguments @(
    'autoscaling',
    'describe-auto-scaling-groups',
    '--auto-scaling-group-names', $asg
)

if (@($asgResult.AutoScalingGroups).Count -ne 1) {

    throw 'No se ha localizado el ASG esperado.'
}

$group = $asgResult.AutoScalingGroups[0]

if (
    $group.MinSize -ne 2 -or
    $group.MaxSize -ne 4 -or
    $group.DesiredCapacity -lt 2 -or
    $group.DesiredCapacity -gt 4
) {

    throw 'Capacidad del ASG fuera del diseno.'
}

if ($group.TargetGroupARNs -notcontains $tg) {

    throw 'El Target Group no esta asociado al ASG.'
}

Write-Host '[OK] Configuracion del ASG correcta' `
    -ForegroundColor Green

Write-Host "Capacidad minima: $($group.MinSize)"
Write-Host "Capacidad deseada: $($group.DesiredCapacity)"
Write-Host "Capacidad maxima: $($group.MaxSize)"

# --------------------------------------------------
# 6. Comprobacion de Target Group
# --------------------------------------------------

$targetResult = Aws-Json -Arguments @(
    'elbv2',
    'describe-target-health',
    '--target-group-arn', $tg
)

$healthyTargets = @(
    $targetResult.TargetHealthDescriptions |
        Where-Object {
            $_.TargetHealth.State -eq 'healthy'
        }
)

$healthyIds = @(
    $healthyTargets | ForEach-Object {
        $_.Target.Id
    }
)

# Identificar las instancias saludables del ASG

$eligible = @{}

foreach ($instance in $group.Instances) {

    if (
        $instance.LifecycleState -eq 'InService' -and
        $instance.HealthStatus -eq 'Healthy' -and
        $healthyIds -contains $instance.InstanceId
    ) {

        $eligible[$instance.InstanceId] = `
            $instance.AvailabilityZone
    }
}

# Comprobar la capacidad disponible

if ($eligible.Count -lt $group.DesiredCapacity) {

    throw 'La capacidad saludable es inferior a la deseada.'
}

# Comprobar la distribucion entre zonas

$availableZones = @(
    $eligible.Values | Sort-Object -Unique
)

if ($availableZones.Count -lt 2) {

    throw 'No existen destinos saludables en dos AZ.'
}

Write-Host "[OK] Instancias saludables: $($eligible.Count)" `
    -ForegroundColor Green

$eligible.GetEnumerator() |
    Select-Object Name, Value |
    Format-Table -AutoSize

# --------------------------------------------------
# 7. Comprobacion de disponibilidad de Flask
# --------------------------------------------------

$health = Invoke-WebRequest `
    -Uri "$url/health" `
    -TimeoutSec 60 `
    -UseBasicParsing

if ($health.StatusCode -ne 200) {

    throw 'El endpoint /health no responde correctamente.'
}

Write-Host '[OK] Endpoint /health disponible' `
    -ForegroundColor Green

# --------------------------------------------------
# 8. Comprobaciones funcionales de RDS y S3
# --------------------------------------------------

$seen = @{}
$ok = 0

foreach ($i in 1..$Requests) {

    try {

        $response = Invoke-RestMethod `
            -Uri "$url/api/status" `
            -TimeoutSec 60

        $id = [string]$response.instance
        $az = [string]$response.az

        if (
            $response.database -ne $true -or
            $response.storage -ne $true
        ) {

            throw 'Fallo en la integracion de RDS o S3.'
        }

        if (
            -not $id -or
            -not $eligible.ContainsKey($id)
        ) {

            throw 'Instancia desconocida o no verificada.'
        }

        if ($eligible[$id] -ne $az) {

            throw 'Zona de disponibilidad inesperada.'
        }

        $seen[$id] = $az
        $ok++

        Write-Host "[OK] Peticion $i - $id - $az" `
            -ForegroundColor Green

        $response | ConvertTo-Json -Compress

    } catch {

        Write-Warning "Peticion ${i}: $($_.Exception.Message)"
    }

    Start-Sleep -Seconds 1
}

# --------------------------------------------------
# 9. Evaluacion de los resultados
# --------------------------------------------------

$zones = @(
    $seen.Values | Sort-Object -Unique
)

Write-Host ''
Write-Host '============================================'
Write-Host ' RESULTADOS DE VERIFICACION RSN-CLOUD'
Write-Host '============================================'

Write-Host "Peticiones realizadas: $Requests"
Write-Host "Peticiones correctas: $ok"
Write-Host "Instancias observadas: $($seen.Count)"
Write-Host "Zonas observadas: $($zones.Count)"

$seen.GetEnumerator() |
    Select-Object Name, Value |
    Format-Table -AutoSize

if ($ok -ne $Requests) {

    throw 'Se han detectado peticiones incorrectas.'
}

if ($zones.Count -lt 2) {

    throw 'Prueba no concluyente: repetir con mas peticiones.'
}

Write-Host ''
Write-Host '[OK] Verificacion completada correctamente.' `
    -ForegroundColor Green

Write-Host '[OK] Aplicacion, RDS y S3 operativos.' `
    -ForegroundColor Green

Write-Host '[OK] Distribucion entre dos AZ observada.' `
    -ForegroundColor Green