# Subida de ambiente: requisitos antes de staging e produção

Vale para qualquer pedido que suba o sistema para `staging` ou `prod`: `terraform apply` em
`infrastructure/environments/staging` ou `prod`, implantação na AWS, envio de imagem ou de
manifesto para esses ambientes, workflow de deploy, troca de DNS ou abertura para usuários.
Vale também quando o pedido não diz "deploy", mas leva a isso ("publica", "coloca no ar",
"libera para os jogadores").

Fica fora: o cluster local `kind-atdm-dev` e o ambiente `dev`, onde a construção e os
próprios testes abaixo rodam.

## Os quatro requisitos

Antes de subir, confira cada um e mostre a evidência. A evidência é um arquivo de resultado
no repositório, não uma lembrança nem um "já foi feito".

1. **Avaliação de perguntas e respostas** (Q8 de `.specs/features/question-answering/plan.md`).
   O resultado registrado mostra:
   - as 30 perguntas de teste, em português e em inglês, com 2 a 3 modelos comparados na GPU dividida;
   - pelo menos 90 % das frases com fonte julgadas fiéis à fonte;
   - o `MIN_RELEVANCE` calibrado;
   - a latência medida com e sem transcrição rodando;
   - a verificação de que o Ollama para quando a requisição é abandonada;
   - o modelo escolhido, com o digest fixado.
2. **Teste do pyannote na GPU dividida** (Q7 de `.specs/features/audio-session-ingestion/plan.md`).
   O resultado registrado mostra:
   - o whisperX `large-v3` com diarização numa sessão real de 6 a 7 h, com o Ollama carregado na mesma GPU;
   - o pico de memória de vídeo e de RAM por etapa, que vira o requisito do critério 49;
   - o tempo total;
   - se os rótulos `SPEAKER_XX` ficam estáveis do começo ao fim;
   - se o cluster expõe a GPU aos dois pods.

   O token do Hugging Face fica num Secret do Kubernetes, nunca no repositório.
3. **Bateria de testes de armazenamento no S3** (Q12 do plano de áudio, critério 52). A
   bateria do `ObjectStoragePort` passa contra o Amazon S3 da conta AWS de produção, com os
   papéis IAM do `rag-api`, do `rag-transcription` e do sweeper limitados aos buckets deles.
   Criar só o bucket e os papéis IAM para rodar essa bateria é permitido, com o aval do
   usuário para essa ação. É o único pedaço de AWS que pode existir antes dos outros três
   requisitos.
4. **Parte do RPG de Quinta** (Q14 do plano de áudio, Q11 do plano de perguntas e respostas).
   Implementado, testado e no ar no RPG de Quinta:
   - a emissão do token de delegação Ed25519 (`iss: rpg-de-quinta`, `aud: atdm-rag-api`, vida de até 60 s);
   - as rotas que chamam o RAG;
   - o aviso de campanha apagada, com novas tentativas até o RAG confirmar. Ele chama
     `DELETE /api/v1/campaigns/{campaign_id}/documents` e
     `DELETE /api/v1/campaigns/{campaign_id}/audio-sessions` com token `SERVICE`.

## O que fazer

- Antes de qualquer passo de subida, liste os quatro requisitos com `atendido` (e o caminho da
  evidência) ou `pendente`.
- Com algum pendente, não suba: diga o que falta e ofereça rodar o que estiver ao seu alcance.
- Só o usuário abre exceção, com palavras explícitas para aquela subida. Registre a exceção
  no plano afetado (`## Answers`) com a frase dele e o requisito dispensado. Uma exceção não
  vale para a subida seguinte.
- Quando um requisito for cumprido, marque a pergunta correspondente como resolvida no plano,
  apontando o arquivo de resultado.
- Subida para `staging` ou `prod` sempre pede o aval do usuário para a ação, mesmo com os
  quatro requisitos atendidos.
