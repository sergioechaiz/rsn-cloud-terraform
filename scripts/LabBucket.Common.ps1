# Shared safeguards for the dedicated AWS Academy bucket (local backend).
$ErrorActionPreference = 'Stop'
$env:AWS_PAGER = ''
$root = Split-Path -Parent $PSScriptRoot
Get-Command aws, terraform -ErrorAction Stop | Out-Null

function Aws-Json {
    param([string[]]$Arguments)
    $result = & aws @Arguments --profile academy --region us-east-1 --output json
    if ($LASTEXITCODE -ne 0) {
        throw "AWS CLI ha fallado: $($Arguments -join ' ')"
    }
    $raw = ($result -join "`n").Trim()
    if ($raw) { return ($raw | ConvertFrom-Json) }
}

$tfvars = Get-Content -LiteralPath (Join-Path $root 'terraform.tfvars') -Raw
$matchesAccount = [regex]::Matches($tfvars, '(?m)^\s*account_id\s*=\s*"([0-9]{12})"[ \t]*(?:#.*)?\r?$')
$matchesProfile = [regex]::Matches($tfvars, '(?m)^\s*aws_profile\s*=\s*"academy"[ \t]*(?:#.*)?\r?$')
$matchesMode = [regex]::Matches($tfvars, '(?m)^\s*use_existing_s3_bucket\s*=\s*true[ \t]*(?:#.*)?\r?$')
if ($matchesAccount.Count -ne 1 -or $matchesProfile.Count -ne 1 -or $matchesMode.Count -ne 1) {
    throw 'Revisa account_id, aws_profile=academy y use_existing_s3_bucket=true en terraform.tfvars.'
}
$identity = Aws-Json -Arguments @('sts','get-caller-identity')
$account = [string]$identity.Account
if ($account -notmatch '^\d{12}$' -or $account -ne $matchesAccount[0].Groups[1].Value) {
    throw 'La cuenta AWS activa no coincide con terraform.tfvars.'
}
$bucket = "rsn-cloud-$account-us-east-1"
$workspace = & terraform "-chdir=$root" workspace show
if ($LASTEXITCODE -ne 0 -or ($workspace -join '').Trim() -ne 'default') {
    throw 'Se requiere el workspace default.'
}

function Assert-NoManagedState {
    param([switch]$AllowMissingState)
    $statePath = Join-Path $root 'terraform.tfstate'
    if (-not (Test-Path -LiteralPath $statePath)) {
        if ($AllowMissingState) { return }
        throw 'No hay estado local para confirmar que se ha completado destroy.'
    }
    $state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
    if ($null -eq $state -or $null -eq $state.PSObject.Properties['resources']) {
        throw 'Estado local no reconocido.'
    }
    $managed = @($state.resources | Where-Object { $_.mode -eq 'managed' -and @($_.instances).Count -gt 0 })
    if ($managed.Count -ne 0) { throw 'Todavia hay recursos administrados en el estado.' }
}

function Get-OwnedBucketCount {
    $count = Aws-Json -Arguments @('s3api','list-buckets','--query',"length(Buckets[?Name=='$bucket'])")
    if ($null -eq $count -or $count -notin @(0,1)) { throw 'Resultado de list-buckets inesperado.' }
    return [int]$count
}

function Assert-BucketOwnerAndRegion {
    $head = Aws-Json -Arguments @('s3api','head-bucket','--bucket',$bucket,'--expected-bucket-owner',$account)
    if ($null -eq $head -or $head.BucketRegion -ne 'us-east-1') {
        throw 'No se pudo verificar la region del bucket con head-bucket (AWS CLI v2 reciente requerida).'
    }
}

function Assert-ProjectBucketTag {
    $tags = Aws-Json -Arguments @('s3api','get-bucket-tagging','--bucket',$bucket,'--expected-bucket-owner',$account)
    $projectTags = @($tags.TagSet | Where-Object { $_.Key -eq 'Project' -and $_.Value -eq 'RSN-Cloud' })
    if ($projectTags.Count -ne 1) { throw 'No se reconoce la etiqueta Project=RSN-Cloud. Revisar manualmente.' }
}
