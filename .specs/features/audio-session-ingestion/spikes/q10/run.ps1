<#
Spike Q10: run SeaweedFS in a throwaway namespace of the kind cluster and run the S3
contract checks against it. Credentials are generated here and live only in this
process and in the namespace's Secret, which is deleted at the end.

Usage: .\run.ps1 -Python <path to a python with boto3 and requests>
#>
param(
    [Parameter(Mandatory = $true)][string]$Python,
    [int]$LocalPort = 18333,
    [string]$Node = "atdm-dev-control-plane",
    [switch]$KeepNamespace
)

$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$ns = "atdm-spike-s3"

if ((kubectl config current-context) -ne "kind-atdm-dev") { throw "kubectl context is not kind-atdm-dev" }

function New-Key([int]$bytes) {
    $b = New-Object byte[] $bytes
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
    return ([System.BitConverter]::ToString($b) -replace "-", "")
}

$identities = [ordered]@{
    "spike-admin"    = @("Admin")
    "spike-api"      = @("Write:raw-audio", "Read:raw-audio")
    "spike-worker"   = @("Read:raw-audio", "Write:raw-audio", "List:raw-audio", "Read:transcripts", "Write:transcripts", "List:transcripts")
    "spike-outsider" = @("Read:other")
}
$config = @{ identities = @() }
foreach ($name in $identities.Keys) {
    $access = "SPK" + (New-Key 8)
    $secret = New-Key 20
    $prefix = $name.ToUpper().Replace("-", "_")
    Set-Item -Path "env:${prefix}_ACCESS_KEY" -Value $access
    Set-Item -Path "env:${prefix}_SECRET_KEY" -Value $secret
    $config.identities += @{ name = $name; credentials = @(@{ accessKey = $access; secretKey = $secret }); actions = $identities[$name] }
}

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("q10-s3-" + [guid]::NewGuid().ToString() + ".json")
$pf = $null
try {
    kubectl apply -f (Join-Path $here "seaweedfs.yaml") | Out-Null
    [System.IO.File]::WriteAllText($tmp, ($config | ConvertTo-Json -Depth 6))
    kubectl create secret generic seaweedfs-s3-config -n $ns --from-file=s3.json=$tmp --dry-run=client -o yaml | kubectl apply -f - | Out-Null
    Remove-Item $tmp -Force
    kubectl rollout restart deployment/seaweedfs -n $ns | Out-Null
    kubectl rollout status deployment/seaweedfs -n $ns --timeout=300s
    Start-Sleep -Seconds 10

    $pf = Start-Process kubectl -ArgumentList "port-forward", "-n", $ns, "svc/seaweedfs", "${LocalPort}:8333" -PassThru -WindowStyle Hidden
    Start-Sleep -Seconds 4

    $env:S3_ENDPOINT = "http://127.0.0.1:$LocalPort"
    $env:SPIKE_KIND_NODE = $Node
    $env:SPIKE_RESULTS_JSON = Join-Path $here "contract-results.json"
    & $Python (Join-Path $here "contract.py")
    $contractExit = $LASTEXITCODE

    Write-Output "--- footprint at rest ---"
    docker exec $Node crictl stats --label "io.kubernetes.pod.namespace=$ns"
    Write-Output "--- disk under /data ---"
    kubectl exec -n $ns deploy/seaweedfs -- du -sh /data
    Write-Output "--- image ---"
    kubectl get pods -n $ns -o jsonpath="{.items[0].status.containerStatuses[0].imageID}"
    Write-Output ""
    Write-Output "contract exit code: $contractExit"
}
finally {
    if (Test-Path $tmp) { Remove-Item $tmp -Force }
    if ($pf -and -not $pf.HasExited) { Stop-Process -Id $pf.Id -Force }
    if (-not $KeepNamespace) { kubectl delete namespace $ns --wait=false | Out-Null; Write-Output "namespace $ns deleted" }
}
