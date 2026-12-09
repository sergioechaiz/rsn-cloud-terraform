# ==================================================
# RSN-Cloud - Prueba de escalabilidad manual
# ==================================================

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
# 2. Funcion auxiliar para AWS CLI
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

# --------------------------------------------------
# 3. Recuperacion de los valores de Terraform
# --------------------------------------------------

$asg = & terraform "-chdir=$root" output -raw asg_name

if ($LASTEXITCODE -ne 0 -or $asg -ne 'RSN-ASG-Web') {

    throw 'Auto Scaling Group inesperado.'
}

$tg = & terraform "-chdir=$root" output -raw target_group_arn

if ($LASTEXITCODE -ne 0) {

    throw 'No se ha podido obtener el Target Group.'
}

$account = Aws-Text -Arguments @(
    'sts', 'get-caller-identity',
    '--query', 'Account',
    '--output', 'text'
)

if ($tg -notlike "arn:aws:elasticloadbalancing:us-east-1:${account}:targetgroup/*") {

    throw 'El Target Group no corresponde a la cuenta activa.'
}

# --------------------------------------------------
# 4. Comprobacion de la capacidad inicial
# --------------------------------------------------

$initialCapacity = Aws-Text -Arguments @(
    'autoscaling', 'describe-auto-scaling-groups',
    '--auto-scaling-group-names', $asg,
    '--query', 'AutoScalingGroups[0].DesiredCapacity',
    '--output', 'text'
)

if ($initialCapacity -ne '2') {

    throw 'La capacidad inicial debe ser de 2 instancias.'
}

Write-Host "[OK] ASG: $asg" -ForegroundColor Green
Write-Host "[OK] Capacidad inicial: $initialCapacity"

# --------------------------------------------------
# 5. Confirmacion de la prueba
# --------------------------------------------------

if ((Read-Host 'Escribe ESCALAR para autorizar la prueba') -ne 'ESCALAR') {

    Write-Host 'Prueba cancelada.'
    return
}

# --------------------------------------------------
# 6. Incremento temporal de capacidad
# --------------------------------------------------

try {

    $null = Aws-Text -Arguments @(
        'autoscaling', 'set-desired-capacity',
        '--auto-scaling-group-name', $asg,
        '--desired-capacity', '3'
    )

    Write-Host 'Capacidad deseada establecida en 3.' `
        -ForegroundColor Green

    Write-Host 'Comprueba el estado desde AWS Console.'

    $null = Read-Host 'Pulsa Enter cuando existan 3 destinos Healthy'

    Aws-Text -Arguments @(
        'elbv2', 'describe-target-health',
        '--target-group-arn', $tg,
        '--output', 'table'
    )

    $null = Read-Host 'Captura las evidencias y pulsa Enter para volver a 2'

} finally {

    # --------------------------------------------------
    # 7. Recuperacion de la capacidad inicial
    # --------------------------------------------------

    try {

        $null = Aws-Text -Arguments @(
            'autoscaling', 'set-desired-capacity',
            '--auto-scaling-group-name', $asg,
            '--desired-capacity', $initialCapacity
        )

        Write-Host 'Capacidad deseada restablecida a 2.' `
            -ForegroundColor Green

    } catch {

        Write-Warning 'Restablece la capacidad desde AWS Console.'
        throw
    }
}

# --------------------------------------------------
# 8. Consulta del estado final
# --------------------------------------------------

Aws-Text -Arguments @(
    'autoscaling', 'describe-auto-scaling-groups',
    '--auto-scaling-group-names', $asg,
    '--query', 'AutoScalingGroups[0].{Min:MinSize,Desired:DesiredCapacity,Max:MaxSize,Instances:Instances[].InstanceId}',
    '--output', 'json'
)

Write-Host 'Comprueba que se recuperan 2 destinos Healthy.'