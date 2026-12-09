# RSN-Cloud - Prepare or verify the external S3 bucket in AWS Academy.
# Default: read-only. -CreateIfMissing: explicit permission to create.
[CmdletBinding()]
param([switch]$CreateIfMissing)
. (Join-Path $PSScriptRoot 'LabBucket.Common.ps1')

$count = Get-OwnedBucketCount
if ($count -eq 1) {
    Assert-BucketOwnerAndRegion
    Assert-ProjectBucketTag
    Write-Host "[OK] Bucket existente verificado: $bucket" -ForegroundColor Green
    return
}
if (-not $CreateIfMissing) {
    throw 'El bucket no existe en la cuenta. Para una instalacion nueva, usa -CreateIfMissing tras Prepare.ps1.'
}
Assert-NoManagedState -AllowMissingState
if ((Read-Host "Confirma la creacion escribiendo $bucket") -ne $bucket) {
    throw 'Creacion cancelada.'
}
# us-east-1 does not require LocationConstraint.
Aws-Json -Arguments @('s3api','create-bucket','--bucket',$bucket) | Out-Null
Assert-BucketOwnerAndRegion
# CLI shorthand avoids native JSON quotation issues in Windows PowerShell.
$tagging = 'TagSet=[{Key=Name,Value=RSN-Static},{Key=Project,Value=RSN-Cloud},{Key=Environment,Value=Development},{Key=ManagedBy,Value=AWS-CLI},{Key=Course,Value=RSN},{Key=Unit,Value=UD01}]'
Aws-Json -Arguments @('s3api','put-bucket-tagging','--bucket',$bucket,'--expected-bucket-owner',$account,'--tagging',$tagging) | Out-Null
Assert-ProjectBucketTag
Write-Host "[OK] Bucket preparado: $bucket" -ForegroundColor Green
Write-Host 'Terraform configurara cifrado, acceso publico, versionado, politicas y objetos.'
