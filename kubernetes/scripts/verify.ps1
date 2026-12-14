$ErrorActionPreference = "Stop"

kubectl config use-context kind-atdm-dev *> $null
if ($LASTEXITCODE -ne 0) {
    throw "Contexto kind-atdm-dev nao encontrado."
}

$pods = kubectl get pods -n atdm --no-headers
Write-Host $pods

$notReady = kubectl get pods -n atdm --no-headers | Select-String -Pattern "\s([0-9]+)/([0-9]+)\s" | Where-Object {
    $_.Matches.Groups[1].Value -ne $_.Matches.Groups[2].Value
}

if ($notReady) {
    throw "Existem pods que nao estao prontos."
}

$api = Invoke-RestMethod -Uri "http://127.0.0.1:30080/api/v1/status" -TimeoutSec 10
$api | ConvertTo-Json -Depth 4

if (-not $api.status -eq "ok") {
    throw "A API nao retornou status ok."
}

Write-Host "Verificacao concluida."
