# ==================================================
# RSN-Cloud - Limpieza controlada de S3 versionado
# ==================================================

$ErrorActionPreference = 'Stop'

# --------------------------------------------------
# 1. Configuracion del entorno
# --------------------------------------------------

$env:AWS_PROFILE = 'academy'
$env:AWS_REGION = 'us-east-1'
$env:AWS_DEFAULT_REGION = 'us-east-1'
$env:AWS_PAGER = ''

$root = Split-Path -Parent $PSScriptRoot

# --------------------------------------------------
# 2. Identificacion del bucket y de la cuenta
# --------------------------------------------------

$bucket = & terraform "-chdir=$root" output -raw bucket_name

if ($LASTEXITCODE -ne 0) {

    throw 'No se ha podido obtener el bucket de Terraform.'
}

$account = aws sts get-caller-identity `
    --profile academy `
    --query Account `
    --output text

if ($LASTEXITCODE -ne 0 -or $account -notmatch '^\d{12}$') {

    throw 'No se ha podido verificar la cuenta AWS.'
}

$expectedBucket = "rsn-cloud-$account-us-east-1"

if ($bucket -ne $expectedBucket) {

    throw "Bucket inesperado: $bucket"
}

# --------------------------------------------------
# 3. Consulta de objetos y versiones
# --------------------------------------------------

$result = aws s3api list-object-versions `
    --profile academy `
    --region us-east-1 `
    --bucket $bucket `
    --expected-bucket-owner $account `
    --output json

if ($LASTEXITCODE -ne 0) {

    throw 'No se han podido consultar las versiones.'
}

$items = $result | ConvertFrom-Json

$entries = @($items.Versions) + @($items.DeleteMarkers)

$entries = @($entries | Where-Object { $null -ne $_ })

# --------------------------------------------------
# 4. Mostrar el contenido que sera eliminado
# --------------------------------------------------

Write-Host "Bucket: $bucket"
Write-Host "Versiones y marcadores: $($entries.Count)"

$entries |
    Select-Object Key, VersionId, IsLatest |
    Format-Table -AutoSize

if ($entries.Count -eq 0) {

    Write-Host 'El bucket ya se encuentra vacio.'
    return
}

# --------------------------------------------------
# 5. Confirmacion explicita
# --------------------------------------------------

if ((Read-Host 'Escribe BORRAR para eliminar todas las versiones mostradas') -ne 'BORRAR') {

    throw 'Operacion cancelada.'
}

# --------------------------------------------------
# 6. Eliminacion de objetos y marcadores
# --------------------------------------------------

foreach ($item in $entries) {

    aws s3api delete-object `
        --profile academy `
        --region us-east-1 `
        --bucket $bucket `
        --expected-bucket-owner $account `
        --key $item.Key `
        --version-id $item.VersionId

    if ($LASTEXITCODE -ne 0) {

        throw "No se pudo eliminar: $($item.Key)"
    }
}

# --------------------------------------------------
# 7. Verificacion final
# --------------------------------------------------

$result = aws s3api list-object-versions `
    --profile academy `
    --region us-east-1 `
    --bucket $bucket `
    --expected-bucket-owner $account `
    --output json

if ($LASTEXITCODE -ne 0) {

    throw 'No se ha podido verificar el contenido final.'
}

$remaining = $result | ConvertFrom-Json

$remainingEntries = @(
    (@($remaining.Versions) + @($remaining.DeleteMarkers)) |
        Where-Object { $null -ne $_ }
)

if ($remainingEntries.Count -gt 0) {

    throw 'El bucket todavia contiene versiones o marcadores.'
}

Write-Host '[OK] Bucket vacio.' -ForegroundColor Green

Write-Host 'Continua con el plan de eliminacion de Terraform.'