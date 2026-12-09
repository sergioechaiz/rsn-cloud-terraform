# RSN-Cloud - Remove only the external Academy bucket AFTER successful destroy.
# Explicit confirmation; verify ownership, project tag and empty state.
[CmdletBinding()]
param()
. (Join-Path $PSScriptRoot 'LabBucket.Common.ps1')
Assert-NoManagedState
if ((Get-OwnedBucketCount) -eq 0) {
    Write-Host '[OK] No hay bucket del proyecto en esta cuenta.' -ForegroundColor Green
    return
}
Assert-BucketOwnerAndRegion
Assert-ProjectBucketTag
function Get-BucketEntries {
    $response = Aws-Json -Arguments @('s3api','list-object-versions','--bucket',$bucket,'--expected-bucket-owner',$account)
    return @((@($response.Versions) + @($response.DeleteMarkers)) | Where-Object { $null -ne $_ })
}
$entries = @(Get-BucketEntries)
Write-Host "Bucket: $bucket; versiones/marcadores: $($entries.Count)"
$entries | Select-Object Key, VersionId | Format-Table -AutoSize
if ((Read-Host "Escribe ELIMINAR $bucket para borrar definitivamente") -ne "ELIMINAR $bucket") {
    throw 'Eliminacion cancelada.'
}
foreach ($entry in $entries) {
    if ([string]::IsNullOrEmpty($entry.VersionId) -or [string]::IsNullOrEmpty($entry.Key)) {
        throw 'Version o clave no reconocida.'
    }
    Aws-Json -Arguments @('s3api','delete-object','--bucket',$bucket,'--expected-bucket-owner',$account,'--key',$entry.Key,'--version-id',$entry.VersionId) | Out-Null
}
if (@(Get-BucketEntries).Count -gt 0) { throw 'Todavia quedan versiones o marcadores.' }
Aws-Json -Arguments @('s3api','delete-bucket','--bucket',$bucket,'--expected-bucket-owner',$account) | Out-Null
if ((Get-OwnedBucketCount) -ne 0) { throw 'No se pudo confirmar la eliminacion; revisa AWS.' }
Write-Host "[OK] Bucket eliminado: $bucket" -ForegroundColor Green
