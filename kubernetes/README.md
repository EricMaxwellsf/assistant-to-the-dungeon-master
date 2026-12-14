# Ambiente Kubernetes on-premises

O ambiente local usa Kind sobre Docker Desktop. Ele recria os principais
componentes da arquitetura sem usar AWS.

## Componentes

- API Go
- Worker Python
- Neo4j
- PostgreSQL
- Redis
- Ollama
- armazenamento persistente por PVC
- Prometheus/Grafana planejados para uma etapa posterior

## Pré-requisitos

- Docker Desktop iniciado;
- `kubectl`;
- `kind`;
- PowerShell 7 ou Windows PowerShell;
- pelo menos 16 GB de RAM disponíveis;
- pelo menos 40 GB livres para imagens e volumes.

## Criar o ambiente

```powershell
.\kubernetes\scripts\setup.ps1
```

O script cria o cluster `atdm-dev`, os PVCs, os workloads e expõe os serviços no
localhost.

O script cria o Secret Kubernetes local com credenciais exclusivas de
desenvolvimento. Senhas locais não são armazenadas em arquivos versionados.

## Serviços locais

| Serviço | URL local |
|---|---|
| API | http://localhost:30080 |
| Neo4j HTTP | http://localhost:30474 |
| Neo4j Bolt | bolt://localhost:30687 |
| Ollama | http://localhost:30114 |
| PostgreSQL | localhost:30432 |
| Redis | localhost:30379 |

## Comandos úteis

```powershell
kubectl get all -n atdm
kubectl get pvc -n atdm
kubectl logs -n atdm deployment/rag-api
kubectl logs -n atdm deployment/rag-ingestion
kubectl get pods -n atdm --watch
```

## Remover o ambiente

```powershell
.\kubernetes\scripts\teardown.ps1
```

Isso exclui o cluster Kind e seus volumes locais.
