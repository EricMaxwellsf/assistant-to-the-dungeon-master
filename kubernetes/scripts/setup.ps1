$ErrorActionPreference = "Stop"

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$kindPath = "C:\Users\$env:USERNAME\AppData\Local\Microsoft\WinGet\Packages\Kubernetes.kind_Microsoft.Winget.Source_8wekyb3d8bbwe\kind.exe"
$kindCommand = Get-Command kind -ErrorAction SilentlyContinue
if ($kindCommand) {
    $kindExecutable = $kindCommand.Source
} elseif (Test-Path $kindPath) {
    $kindExecutable = $kindPath
} else {
    throw "kind nao encontrado. Instale com: winget install --id Kubernetes.kind --exact"
}

docker info *> $null
if ($LASTEXITCODE -ne 0) {
    throw "Docker Desktop nao esta pronto."
}

& $kindExecutable get clusters | Out-String | ForEach-Object {
    if ($_ -match "(^|\n)atdm-dev($|\n)") {
        throw "Cluster atdm-dev ja existe. Use teardown.ps1 ou remova-o manualmente."
    }
}

Write-Host "Criando cluster atdm-dev..."
& $kindExecutable create cluster --config (Join-Path $repoRoot "kubernetes\kind-cluster.yaml")
if ($LASTEXITCODE -ne 0) {
    throw "Falha ao criar o cluster Kind."
}

Write-Host "Construindo a API Go..."
docker build -t atdm/rag-api:dev (Join-Path $repoRoot "services\rag-api")
if ($LASTEXITCODE -ne 0) {
    throw "Falha ao construir atdm/rag-api:dev."
}

Write-Host "Construindo o worker Python..."
docker build -t atdm/rag-ingestion:dev (Join-Path $repoRoot "services\rag-ingestion")
if ($LASTEXITCODE -ne 0) {
    throw "Falha ao construir atdm/rag-ingestion:dev."
}

Write-Host "Carregando imagens no Kind..."
& $kindExecutable load docker-image atdm/rag-api:dev --name atdm-dev
& $kindExecutable load docker-image atdm/rag-ingestion:dev --name atdm-dev

Write-Host "Aplicando manifests..."
kubectl apply -k (Join-Path $repoRoot "kubernetes\base")
$postgresPassword = [guid]::NewGuid().ToString("N")
kubectl create secret generic atdm-dev-secrets `
    --namespace atdm `
    --from-literal=postgres-user=atdm `
    --from-literal=postgres-password=$postgresPassword `
    --dry-run=client `
    --output=yaml | kubectl apply -f -

Write-Host "Aguardando API e worker..."
kubectl rollout status -n atdm deployment/rag-api --timeout=180s
kubectl rollout status -n atdm deployment/rag-ingestion --timeout=180s
kubectl rollout status -n atdm statefulset/postgres --timeout=300s
kubectl rollout status -n atdm statefulset/neo4j --timeout=300s
kubectl rollout status -n atdm deployment/redis --timeout=300s
kubectl rollout status -n atdm deployment/ollama --timeout=300s

Write-Host ""
Write-Host "Ambiente pronto."
Write-Host "API:       http://localhost:30080"
Write-Host "Neo4j:     http://localhost:30474"
Write-Host "Ollama:    http://localhost:30114"
Write-Host ""
& kubectl get pods -n atdm
