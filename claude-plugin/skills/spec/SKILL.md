---
name: spec
description: Spec-driven para uma feature do projeto - mede o tamanho, pergunta as decisões de produto em menus, escreve .specs/<feature>/spec.md com critérios EARS e, se preciso, tasks.md, executa tarefa a tarefa com gate (dev test, dev lint) e um commit cada e, num projeto do dev, revisa com um subagente de sessão limpa e abre o pull request pelo dev pr. Use para especificar, planejar, implementar ou retomar uma feature em .specs/.
allowed-tools: Bash(dev test:*), Bash(dev lint:*), Bash(dev exec:*), Bash(dev pr:*), Bash(git status:*), Bash(git diff:*), Bash(git log:*), Bash(git show:*), Bash(git merge-base:*), Bash(git remote:*), Bash(git branch:*), Bash(git switch:*), Bash(git add:*), Bash(git commit:*), Bash(git push:*), Bash(rtk git status:*), Bash(rtk git diff:*), Bash(rtk git log:*), Bash(rtk git show:*), Bash(rtk git branch:*), Bash(rtk git add:*), Bash(rtk git commit:*), Bash(rtk git push:*)
---

# Spec

Versão enxuta do TLC Spec-Driven (Tech Leads Club, Felipe Rodrigues, CC-BY-4.0): as mesmas fases, o mesmo tamanho adaptável e os critérios EARS, sem scripts; acrescenta o review por um subagente e o pull request. Fale com o usuário em português, curto; o detalhe fica nos arquivos. Depois das aprovações, o fluxo segue sozinho até o PR: o usuário só responde às perguntas.

## 0. Começo

- Sem pedido (só `/dev:spec`): liste as features de `.specs/` com o status e as tarefas abertas, e pergunte qual retomar.
- Com `.specs/<feature>/` já existente para o pedido: retome do ponto marcado no `spec.md` e no `tasks.md`.
- Leia antes o `CLAUDE.md` e, se houver, o `PRODUCT.md` do projeto.
- Com `dev.conf` na raiz, o fluxo vai até o pull request (passos 8 e 9); sem ele, termina no fechamento (passo 7).

## 1. Medir

Classifique e diga em uma linha:

| Tamanho | Quando | Fases |
|---|---|---|
| Pequena | até 3 arquivos, cabe numa frase | spec de uma linha no chat → executar |
| Média | feature clara, menos de 10 passos | perguntas → spec → aprovação → executar (tarefas implícitas) |
| Grande | vários componentes | perguntas → spec + design → aprovação → tarefas → aprovação → executar |
| Complexa | domínio novo, ambiguidade | igual à grande, pesquisando antes (código e, se disponível, Context7) e discutindo as zonas cinzentas |

## 2. Perguntar, antes da spec

- Fato é com você: leia o código, rode comandos, consulte a documentação. Nunca pergunte o que dá para descobrir.
- Decisão é do usuário: escopo, papéis, comportamento, aparência, desvio de uma captura ou modelo que ele mandou. Pergunte com a ferramenta de perguntas do Claude Code (AskUserQuestion): até 4 perguntas por rodada, 2 a 4 opções concretas cada, a recomendada primeiro com "(Recomendado)" e o motivo em uma linha na descrição. Pergunta sem alternativas vai em texto.
- Faça rodadas até não sobrar decisão do usuário. Escolha pequena que não é de produto vira suposição na spec, para ele corrigir se quiser.
- "Você decide" é resposta: registre a sua escolha como `delegado`. Assunto que ele não quis discutir vai para as suposições como `recusado`, com a sua escolha.
- Na feature pequena, pergunte só se houver ambiguidade de verdade.
- Grave cada resposta no `spec.md` no mesmo turno: o chat pode ser compactado.

## 3. Spec

`.specs/<feature>/spec.md` (`<feature>` em kebab-case):

```markdown
# <Feature>
**Tamanho**: média · **Status**: rascunho

## Objetivo
<uma ou duas frases>

## Critérios
- C1: QUANDO <evento>, O SISTEMA DEVE <resposta>
- C2: ENQUANTO <estado>, O SISTEMA DEVE <comportamento>
- C3: SE <situação indesejada>, ENTÃO O SISTEMA DEVE <reação>

## Fora do escopo

## Suposições e decisões
| Item | Escolha | Motivo | Origem |
|---|---|---|---|

## Checks
| Critério | Teste | Comando | Resultado |
|---|---|---|---|
```

Cada critério é testável e tem um check. Mostre um resumo curto e pergunte pelo AskUserQuestion, com as opções `Aprovar` e `Ajustar`. Aprovar: grave `**Status**: aprovada (<data>) - "<palavras dele>"` e siga sem outra parada. Ajustar: mude o que ele pedir e pergunte de novo. A feature pequena não tem arquivo nem parada.

## 4. Design (grande e complexa)

Seção `## Design` no `spec.md`: o que muda e onde, o mecanismo de cada parte (por exemplo SCSS, template ou renderer num tema Moodle), riscos. Na complexa, pesquise antes de propor.

## 5. Tarefas (grande e complexa)

`.specs/<feature>/tasks.md`:

```markdown
- [ ] T1 <título> · critérios C1, C2 · depende de: - · gate: <comando>
```

Uma tarefa entrega algo verificável em poucos arquivos. Num projeto com `dev.conf`, o gate de toda tarefa é `dev lint --changed && dev test --changed`: a receita escolhe os testes do que mudou (o teste alterado; no navegador, só as features ou specs alteradas) e deixa as suítes inteiras para o fechamento. Nunca ponha uma suíte de navegador inteira (`dev test behat`, `dev test e2e`) no gate de uma tarefa. Aprovação pelo mesmo menu da spec, gravada do mesmo jeito.

## 6. Executar

Antes do primeiro commit, se estiver no branch principal, crie `feat/<feature>` (`git switch -c`), sem perguntar. Para cada tarefa (na média, para cada passo lógico):

1. Escreva ou ajuste o teste a partir do critério: o teste afirma o que a spec pede, nunca espelha a implementação.
2. Implemente. Em tela, use a skill `impeccable`, se disponível, e confira no navegador com o Playwright (projetos do dev: `https://<projeto>.localhost`).
3. Rode o gate. Num projeto com `dev.conf`: `dev lint --changed` e `dev test --changed`, uma linha por execução (a saída inteira fica em `~/.dev/test/<projeto>/`); fora dele, os comandos do projeto. Falhou: corrija; depois de três tentativas sem passar, pare e mostre o erro ao usuário.
4. Marque `[x]` no `tasks.md` e faça um commit só desta tarefa, no padrão de mensagem do projeto, com o `tasks.md` junto.

Nunca dê uma tarefa por feita sem o gate passar. Não rode `dev down`, `dev destroy`, `dev restore` nem `dev db import`.

## 7. Fechar

Num projeto com `dev.conf`, rode antes `dev lint --since <base>` e `dev test --since <base>` (`<base>`: o branch de onde a feature saiu, o `GIT_BASE` do `dev.conf` ou `main`): as suítes inteiras dos plugins e temas tocados, inclusive as de navegador. Falhou: corrija, faça um commit de correção e rode de novo. Depois, rode o comando de cada check, preencha a coluna Resultado, mude o status para `concluída`, faça o commit da spec e mostre a tabela. Sem `dev.conf`, o fluxo termina aqui: diga que o review e o pull request exigem um projeto do dev.

## 8. Revisar (com `dev.conf`)

1. Chaves do PR: `GIT_PROVIDER`, `GIT_REMOTE`, `GIT_BASE` e `PR_MODE` no `dev.conf` ou em `~/.dev/config`. Faltando, veja os remotos (`git remote -v`), pergunte pelo AskUserQuestion o que não der para deduzir e grave com `dev pr setup --provider <p> --remote <r> --base <b> --mode <m>`, com commit do `dev.conf`.
2. Chame o subagente `dev:reviewer` (ferramenta Agent), com o caminho do `spec.md`, o branch base e, se o `APP` do `dev.conf` for `moodle` ou `wordpress`, o checklist `${CLAUDE_SKILL_DIR}/review/<APP>.md`. Ele roda em sessão limpa, só lê e devolve os achados.
3. Sem achados: status `revisada`, commit da spec e siga. Com achados: corrija cada um (o que for decisão de produto vai ao usuário pelo AskUserQuestion), rode `dev lint --since <base>` e `dev test --since <base>` e faça um commit de correção; depois chame um revisor novo. Depois de 2 rodadas ainda com achados, pare e mostre o que sobrou.

## 9. Pull request (com `dev.conf`)

Escreva o corpo num arquivo fora do projeto (`mktemp`): objetivo, critérios, a tabela de checks e o caminho da spec. Rode `dev pr --title "<título da spec>" --body-file <arquivo>`: ele confere a ferramenta e o login, faz o push e abre o PR no modo do projeto (`draft`, `ready` ou `auto`, que espera o CI, faz o merge e volta ao base atualizado). Mostre a URL. Falhou: rode `dev pr doctor`, mostre o que ele apontou e pare; o que pede senha, login ou sudo o usuário conserta digitando `! dev pr doctor --fix`. Retomar é rodar o `dev pr` de novo: ele reaproveita o PR aberto.

Nunca aprove o próprio PR, nunca faça o merge por fora do `dev pr` e nunca use `--admin` ou bypass de política. Para acompanhar o CI de um PR aberto, sugira ao usuário digitar `/steward`.
