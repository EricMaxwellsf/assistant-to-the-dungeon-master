# Terraform

Este diretório contém o contrato arquitetural da infraestrutura.

## Estado atual

AWS é o provedor cloud padrão. Os módulos continuam separados por responsabilidade,
mas os ambientes estão preparados para configurar o provider AWS.

Os módulos ainda são contratos de interfaces e não criam todos os recursos AWS.
A implementação concreta de cada contrato deve ser adicionada em
`infrastructure/providers/aws/`.

Azure e GCP permanecem referências alternativas, não ambientes ativos.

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
