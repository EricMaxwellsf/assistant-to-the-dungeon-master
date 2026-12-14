# AWS implementation

Implementar os módulos base com:

- EKS;
- RDS for PostgreSQL;
- S3;
- Secrets Manager;
- Route 53;
- CloudWatch;
- External Secrets Operator;
- S3 state backend;
- DynamoDB state locking.

Neo4j pode usar StatefulSet no EKS ou EC2. Para produção inicial,
EKS + PostgreSQL gerenciado + Neo4j standalone é uma combinação simples.
