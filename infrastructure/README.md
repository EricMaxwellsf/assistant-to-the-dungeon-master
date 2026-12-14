# Terraform

Este diretório contém o contrato arquitetural da infraestrutura.

## Estado atual

O ambiente `dev` segue a proposta on-premises para desenvolvimento e estudo:
K3s/Kubernetes local, Docker Compose, PostgreSQL, Neo4j, Redis, Ollama, storage
local e MinIO.

AWS continua disponível como opção cloud para `staging` e `prod`. Os módulos
seguem separados por responsabilidade e podem ser implementados em
`infrastructure/providers/aws/`.

Azure e GCP permanecem referências alternativas.

## Estrutura

```text
infrastructure/
├── environments/
│   ├── dev/
│   ├── staging/
│   └── prod/
├── modules/
│   ├── network/
│   ├── kubernetes/
│   ├── postgres/
│   ├── neo4j/
│   ├── redis/
│   ├── ollama/
│   ├── object-storage/
│   ├── secrets/
│   ├── observability/
│   └── applications/
└── providers/
    ├── aws/
    ├── local/
    ├── azure/
    └── gcp/
```

## Validação inicial

```powershell
terraform -chdir=infrastructure/environments/dev fmt -check
terraform -chdir=infrastructure/environments/dev init -backend=false
terraform -chdir=infrastructure/environments/dev validate
```

Também execute:

```powershell
terraform -chdir=infrastructure/environments/dev plan
```

somente após configurar um provedor e um backend.

## Convenções

- state por ambiente;
- variáveis com nomes consistentes;
- outputs com nomes estáveis;
- segredo marcado como `sensitive`;
- no recurso recebe IP público sem justificativa;
- providers fixados por major version;
- módulos pequenos e independentes;
- naming com `project-environment-resource`;
- tags ou labels comuns;
- Terraform formatado antes do commit;
- plano aprovado antes do apply.
