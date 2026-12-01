---
name: spec
description: Spec-driven para uma feature do projeto - mede o tamanho, pergunta as decisões de produto em menus, escreve .specs/<feature>/spec.md com critérios EARS e, se preciso, tasks.md, e executa tarefa a tarefa com gate (dev test, dev lint) e um commit cada. Use para especificar, planejar ou implementar uma feature com spec, ou retomar uma em .specs/.
---

# Spec

Versão enxuta do TLC Spec-Driven (Tech Leads Club, Felipe Rodrigues, CC-BY-4.0): as mesmas fases, o mesmo tamanho adaptável e os critérios EARS, sem subagentes, sem scripts e sem verificador. Fale com o usuário em português, curto; o detalhe fica nos arquivos.

## 0. Começo

- Sem pedido (só `/dev:spec`): liste as features de `.specs/` com o status e as tarefas abertas, e pergunte qual retomar.
- Com `.specs/<feature>/` já existente para o pedido: retome do ponto marcado no `spec.md` e no `tasks.md`.
- Leia antes o `CLAUDE.md` e, se houver, o `PRODUCT.md` do projeto.

## 1. Medir

Classifique e diga em uma linha:

| Tamanho | Quando | Fases |
|---|---|---|
| Pequena | até 3 arquivos, cabe numa frase | spec de uma linha no chat → executar |
| Média | feature clara, menos de 10 passos | perguntas → spec → aprovação → executar (tarefas implícitas) |
| Grande | vários componentes | perguntas → spec + design → aprovação → tarefas → aprovação → executar |
| Complexa | domínio novo, ambiguidade | igual à grande, pesquisando antes (código, Context7) e discutindo as zonas cinzentas |

## 2. Perguntar, antes da spec

- Fato é com você: leia o código, rode comandos, consulte o Context7. Nunca pergunte o que dá para descobrir.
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

Cada critério é testável e tem um check. Mostre a spec e pare: só siga com a aprovação do usuário, gravada como `**Status**: aprovada (<data>) - "<palavras dele>"`. A feature pequena não tem arquivo nem parada.

## 4. Design (grande e complexa)

Seção `## Design` no `spec.md`: o que muda e onde, o mecanismo de cada parte (por exemplo SCSS, template ou renderer num tema Moodle), riscos. Na complexa, pesquise antes de propor.

## 5. Tarefas (grande e complexa)

`.specs/<feature>/tasks.md`:

```markdown
- [ ] T1 <título> · critérios C1, C2 · depende de: - · gate: <comando>
```

Uma tarefa entrega algo verificável em poucos arquivos. Mostre e pare para a aprovação, gravada como na spec.

## 6. Executar

Antes do primeiro commit, se estiver no branch principal, proponha criar `feat/<feature>`. Para cada tarefa (na média, para cada passo lógico):

1. Escreva ou ajuste o teste a partir do critério: o teste afirma o que a spec pede, nunca espelha a implementação.
2. Implemente. Em tela, use a skill `impeccable`; confira no navegador com o Playwright (projetos do dev: `https://<projeto>.localhost`).
3. Rode o gate. Num projeto com `dev.conf`, os gates são os comandos do dev: `dev test <suíte> [args]` e `dev lint --changed`; fora dele, os do projeto. Falhou: corrija; depois de três tentativas sem passar, pare e mostre o erro ao usuário.
4. Marque `[x]` no `tasks.md` e faça um commit só desta tarefa, no padrão de mensagem do projeto, com o `tasks.md` junto.

Nunca dê uma tarefa por feita sem o gate passar. Não rode `dev down`, `dev destroy`, `dev restore` nem `dev db import`.

## 7. Fechar

Rode o comando de cada check, preencha a coluna Resultado, mude o status para `concluída` e mostre a tabela. Na grande e na complexa, sugira `/code-review` antes do pull request.
