# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users
Quem desenvolve com o dev: uma pessoa, no WSL2 ou no Linux, tocando um projeto PHP ou Node (WordPress, Moodle, Laravel) com o Claude Code. A cena do `dev web`: o Claude trabalha no terminal numa feature longa (`/dev:spec`), e o painel fica aberto numa segunda tela para conferir de relance em que ponto o trabalho está, sem abrir o `tasks.md` nem rolar o chat.

## Product Purpose
O dev é o ambiente de desenvolvimento sem Docker: um comando (`dev`) que instala runtimes estáticos, serve cada projeto em `https://<projeto>.localhost`, roda testes e lint, e leva uma feature da spec ao pull request com o Claude Code. O `dev web` é a primeira interface gráfica dele: rodado dentro de um projeto, abre no navegador o acompanhamento daquele projeto e da feature em andamento. Sucesso: a pessoa sabe, num olhar, em que fase a feature está, o que vem a seguir, o estado do git e quanto de Claude a feature consumiu.

## Positioning
O painel não é um monitor genérico de agente nem uma IDE: ele lê os artefatos que o próprio fluxo do dev produz (spec com critérios EARS, `tasks.md` com gate por tarefa, commits por tarefa, review por subagente, `dev pr`) e mostra o fluxo inteiro, da spec ao merge, como uma linha só.

## Operating Context
- Um projeto por vez: `dev web` dentro do projeto abre aquele projeto.
- O painel só acompanha; o trabalho acontece no terminal, no Claude Code.
- Fases do fluxo `/dev:spec`: medir, perguntas, spec (rascunho, aprovada), design, tarefas (aprovadas), execução tarefa a tarefa com gate e commit, fechamento (checks, concluída), review pelo `dev:reviewer` (revisada), `dev pr` (draft, ready ou auto), CI, merge.
- Fontes: `.specs/<feature>/spec.md` e `tasks.md`, o git do projeto, o provedor do PR (`gh` ou `az`), e os transcripts do Claude Code em `~/.claude/projects/` (uso de tokens por mensagem, com `gitBranch` e subagentes).

## Capabilities and Constraints
- Servido pelo próprio dev em `https://dev.localhost`, backend Go no WSL atrás do nginx do dev, página React; sem app desktop.
- Consumo do Claude em tokens (entrada, saída, cache) e custo equivalente em USD pela tabela da API, rotulado como equivalente: quem usa assinatura não paga por token.
- Estimativa de consumo vem do histórico do projeto (features entregues do mesmo tamanho, ajustada pelo número de tarefas); ao fim, estimado contra real.
- Só leitura: sem terminal embutido, sem chat, sem ações no MVP.
- Prosa em português do Brasil; nomes de comando, arquivo e chave em inglês.

## Brand Commitments
- O `dev web` segue o padrão da categoria de propósito: painel escuro de ferramenta de desenvolvedor, no estilo IDE, executado com acabamento no nível do Linear (escolha do usuário, 2026-12-03).

## Evidence on Hand
- Specs reais do próprio repositório em `.specs/` (`spec-to-pr`, `claude-version-upgrade`, `dev-web`).
- Não há histórico de consumo publicado nem números de custo confirmados: qualquer número numa tela de demonstração é sintético e deve ser rotulado.

## Product Principles
1. O fluxo é o produto: toda tela responde "em que fase estamos e o que vem agora".
2. Ler os artefatos do dev, não inventar estado: o painel mostra o que está nos arquivos, no git e no provedor.
3. De relance, numa segunda tela: densidade com hierarquia, nada que exija clicar para saber se está tudo bem.
4. Números honestos: custo é equivalente, estimativa diz de onde veio.
