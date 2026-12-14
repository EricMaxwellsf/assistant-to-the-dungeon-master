# Terraform

Este diretório contém o contrato arquitetural da infraestrutura.

## Estado atual

Os módulos são contratos de interfaces. Eles ainda não criam recursos de cloud:
o provedor AWS, Azure ou GCP deve ser escolhido antes da implementação concreta.

Isso permite validar a organização, as dependências entre módulos e os ambientes
sem introduzir uma opção de provedor prematura.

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
