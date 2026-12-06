---
version: 1
slug: "web-ui"
primary_target: "web/ui"
related_targets: []
---

# dev web: painel do projeto

Modo: Operate. Uma pessoa, segunda tela, acompanha a feature em andamento enquanto o Claude trabalha no terminal. Só leitura.

## Direction contract

THESIS: O fluxo da feature, da spec ao merge, é a espinha da tela: uma linha de fases sempre visível diz em que ponto estamos e o que vem agora. Recusa o painel de cartões soltos e o monitor de agente genérico.

OWN-WORLD: Padrão da categoria, escuro, régua Linear, com o laranja do Claude como primária. Fundo grafite levemente quente em três camadas (shell, painel, elevado), bordas de 1px, Inter 13px com números tabulares, JetBrains Mono só para hash, branch, ids de tarefa e tokens. Laranja #D97757 para o que é atual (fase, tarefa, consumo em curso); verde para concluído; amarelo para alerta; vermelho para falha. Ícones de traço 1.5px.

STORY: A pessoa vê a fase atual e a próxima tarefa, confere se o gate passou, vê o estado do git e quanto de Claude foi gasto contra a estimativa; ao fim, vê o estimado contra o real e o PR mergeado.

FIRST VIEWPORT: Tela de altura fixa, sem rolagem da página a partir de 1350×490. Barra superior com o projeto; lateral com branch, últimos commits e ferramentas do projeto; no centro, o título da feature, a linha do fluxo em 8 fases, as tarefas em blocos (id, gate, tokens e tempo) e a linha do tempo por faixa; à direita, o painel Claude (limites de 5 h e semana, consumo da feature contra a estimativa, detalhes recolhidos); barra de status embaixo.

FORM: canon (padrão da categoria escolhido pelo usuário), régua Linear. seed: 3b280ae3d397de70

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
