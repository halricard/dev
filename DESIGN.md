---
name: dev web
description: Painel escuro de ferramenta de desenvolvimento, de altura fixa, que acompanha uma feature da spec ao merge.
colors:
  shell: "#0e0e0d"
  sidebar: "#121211"
  panel: "#151513"
  raised: "#1b1b19"
  hover: "#22221f"
  line: "#272724"
  line-strong: "#32312d"
  text: "#ecebe6"
  text-muted: "#aeaca4"
  text-faint: "#908e86"
  ink: "#141413"
  accent: "#d97757"
  accent-text: "#e9a184"
  accent-soft: "rgba(217,119,87,.15)"
  ok: "#4cc38a"
  ok-text: "#7fd8ad"
  ok-soft: "rgba(76,195,138,.13)"
  warn: "#e8c547"
  bad: "#f2555a"
typography:
  headline:
    fontFamily: "Inter, ui-sans-serif, system-ui, -apple-system, Segoe UI, sans-serif"
    fontSize: "17px"
    fontWeight: 600
    lineHeight: 1.45
    letterSpacing: "-0.015em"
  title:
    fontFamily: "Inter, ui-sans-serif, system-ui, -apple-system, Segoe UI, sans-serif"
    fontSize: "13px"
    fontWeight: 600
    lineHeight: 1.45
  body:
    fontFamily: "Inter, ui-sans-serif, system-ui, -apple-system, Segoe UI, sans-serif"
    fontSize: "13px"
    fontWeight: 400
    lineHeight: 1.45
    fontFeature: "\"cv11\", \"ss01\""
  label:
    fontFamily: "Inter, ui-sans-serif, system-ui, -apple-system, Segoe UI, sans-serif"
    fontSize: "12px"
    fontWeight: 500
    lineHeight: 1.45
  meta:
    fontFamily: "Inter, ui-sans-serif, system-ui, -apple-system, Segoe UI, sans-serif"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: 1.45
  mono:
    fontFamily: "JetBrains Mono, ui-monospace, SFMono-Regular, Menlo, monospace"
    fontSize: "12px"
    fontWeight: 400
    letterSpacing: "-0.01em"
    fontFeature: "\"tnum\""
  mono-id:
    fontFamily: "JetBrains Mono, ui-monospace, SFMono-Regular, Menlo, monospace"
    fontSize: "13px"
    fontWeight: 600
    lineHeight: 1
rounded:
  bar: "3px"
  xs: "4px"
  row: "5px"
  sm: "6px"
  tile: "8px"
  md: "10px"
  full: "999px"
spacing:
  xxs: "3px"
  xs: "4px"
  sm: "6px"
  md: "8px"
  lg: "10px"
  xl: "12px"
  xxl: "16px"
components:
  top-bar:
    backgroundColor: "{colors.shell}"
    textColor: "{colors.text}"
    padding: "0 14px"
    height: "38px"
  sidebar:
    backgroundColor: "{colors.sidebar}"
    padding: "10px"
    width: "224px"
  branch-chip:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.text}"
    rounded: "{rounded.sm}"
    padding: "6px 8px"
  commit-row:
    textColor: "{colors.text-muted}"
    rounded: "{rounded.row}"
    padding: "3px 6px"
  tool-row:
    textColor: "{colors.text-muted}"
    rounded: "{rounded.row}"
    padding: "1px 6px"
    height: "21px"
  row-hover:
    backgroundColor: "{colors.hover}"
  pill-active:
    backgroundColor: "{colors.accent-soft}"
    textColor: "{colors.accent-text}"
    rounded: "{rounded.full}"
    padding: "0 9px"
    height: "24px"
  pill-done:
    backgroundColor: "{colors.ok-soft}"
    textColor: "{colors.ok-text}"
    rounded: "{rounded.full}"
    padding: "0 9px"
    height: "24px"
  panel:
    backgroundColor: "{colors.raised}"
    textColor: "{colors.text}"
    rounded: "{rounded.md}"
  panel-header:
    typography: "{typography.title}"
    padding: "7px 12px"
  flow-node:
    rounded: "{rounded.full}"
    size: "20px"
  task-tile:
    textColor: "{colors.text-faint}"
    rounded: "{rounded.tile}"
    padding: "7px 10px"
  task-tile-done:
    backgroundColor: "{colors.ok-soft}"
    textColor: "{colors.text-muted}"
  task-tile-active:
    backgroundColor: "{colors.accent-soft}"
    textColor: "{colors.accent-text}"
  timeline-segment:
    backgroundColor: "{colors.text-faint}"
    rounded: "{rounded.bar}"
    height: "6px"
  timeline-segment-done:
    backgroundColor: "{colors.ok}"
  timeline-segment-active:
    backgroundColor: "{colors.accent}"
  limit-bar:
    backgroundColor: "{colors.line}"
    rounded: "{rounded.bar}"
    height: "6px"
  limit-bar-fill:
    backgroundColor: "{colors.text-faint}"
    rounded: "{rounded.bar}"
  limit-bar-fill-warn:
    backgroundColor: "{colors.warn}"
  limit-bar-fill-run:
    backgroundColor: "{colors.accent}"
  limit-bar-fill-ok:
    backgroundColor: "{colors.ok}"
  status-bar:
    backgroundColor: "{colors.shell}"
    textColor: "{colors.text-faint}"
    typography: "{typography.meta}"
    padding: "0 12px"
    height: "26px"
---

# Design System: dev web

## Overview

**Creative North Star: "A Linha do Fluxo"**

O dev web é um painel de ferramenta de desenvolvimento, escuro, no padrão da categoria (painel de IDE), com o Linear como régua de acabamento e o laranja do Claude como única voz de destaque. A tela mora numa segunda tela, ao lado do terminal onde o Claude trabalha, e deve parecer da mesma família do editor: grafite levemente quente em camadas, bordas de 1px, Inter pequena e precisa, números tabulares.

A espinha é a linha do fluxo da feature em oito fases (spec, aprovação, tarefas, implementação, revisão, pull request, CI, merge), sempre logo abaixo do título. Em volta dela, tudo cabe numa tela de altura fixa, como uma IDE: barra superior, lateral com git e ferramentas, área central com tarefas e linha do tempo, painel Claude à direita, barra de status embaixo. Cada painel rola por dentro; a página não rola a partir de 1350×490.

A cor carrega estado e só estado. Laranja diz "atual" (fase, tarefa, consumo em curso, o agora); verde diz "concluído"; amarelo diz "alerta"; vermelho fica reservado para falha. Tudo o mais é grafite e cinza quente.

**Key Characteristics:**
- Grafite quente em camadas tonais (shell, lateral, painel, elevado), sem sombras de profundidade.
- Bordas de 1px como separação estrutural.
- Inter 13px com números tabulares; JetBrains Mono só para hash, branch, id de tarefa e tokens.
- Um acento laranja para o atual; verde, amarelo e vermelho são semânticos.
- Altura fixa de 100vh com rolagem interna por painel.
- Linha do fluxo de oito fases e linha do tempo por faixa como componentes-assinatura.

## Colors

Grafite com um toque quente, o laranja do Claude como única voz e três cores de estado.

### Primary
- **Laranja do Claude** (accent): a fase atual na linha do fluxo (anel, ponto e trecho do trilho), a borda da tarefa em andamento, o segmento ativo e a linha "agora" na linha do tempo, o preenchimento do consumo da feature em curso, o anel de foco, a marca "d". É o "você está aqui" da tela.
- **Laranja de Texto** (accent-text): a versão clara para texto sobre grafite: hashes de commit, links, horário da fase atual, id e números da tarefa ativa, pílula ativa, item em curso na barra de status.
- **Halo Laranja** (accent-soft): fundo da pílula ativa e da tarefa ativa, halo de 4px em volta do nó atual; a seleção de texto usa o mesmo laranja a 34%.

### Secondary
- **Verde Concluído** (ok): nós e trilhos concluídos, ícone e gate de tarefa feita, segmentos e marcadores concluídos na linha do tempo, ponto de ferramenta pronta, ponto "ao vivo", consumo de feature entregue.
- **Verde de Texto** (ok-text): pílula "Entregue", diferença favorável contra a estimativa, PR mergeado na barra de status.
- **Halo Verde** (ok-soft): fundo da pílula e da tarefa concluídas, halo do ponto "ao vivo".

### Tertiary
- **Amarelo de Alerta** (warn): só alerta. Limite perto do fim (percentual, preenchimento e legenda), ferramenta com pendência (ponto e valor), percentual em alerta na barra de status.
- **Vermelho de Falha** (bad): reservado para gate reprovado, CI quebrado e erro. Está declarado, mas os estados construídos (em andamento e entregue) ainda não mostram uma falha.

### Neutral
- **Shell** (shell): fundo geral, barra superior e barra de status.
- **Lateral** (sidebar): a coluna de branch, commits e ferramentas.
- **Painel** (panel): fundo da área central e do chip de branch.
- **Elevado** (raised): caixas sobre o painel (linha do fluxo, Tarefas, Atividade, Claude) e o fundo que recorta nós e marcadores sobre trilhos.
- **Hover** (hover): fundo de linha sob o ponteiro (commits, ferramentas).
- **Linha** (line): bordas de painel, divisórias, trilho das barras de limite, eixo e guias da linha do tempo.
- **Linha Forte** (line-strong): borda do chip de branch e das tarefas, trilho e anel das fases pendentes, divisória do consumo da feature, polegar da barra de rolagem.
- **Texto** (text), **Texto Secundário** (text-muted), **Texto Apagado** (text-faint): três níveis; o apagado serve a metadados, horários, rótulos de seção e eixo, e também é o preenchimento neutro das barras de limite e dos segmentos genéricos.
- **Tinta** (ink): texto escuro sobre cor cheia, na marca laranja e no ✓ do nó verde.

### Named Rules
**The State-Only Color Rule.** Cor saturada só aparece para dizer estado: laranja é atual, verde é concluído, amarelo é alerta, vermelho é falha. Nenhuma superfície, título ou ícone recebe cor por enfeite.

**The Neutral-Until-Warning Rule.** Barras de limite (janela de 5 horas, semana) são cinza apagado até virarem alerta, quando passam inteiras para amarelo (preenchimento, percentual e legenda). Laranja nunca mede limite: ele mede só o consumo da feature em curso.

**The Soft-Plus-Text Rule.** Todo estado colorido em superfície vem em par: o fundo translúcido (`*-soft`) com o texto na versão clara (`*-text`), nunca a cor cheia como texto pequeno sobre grafite.

## Typography

**Body Font:** Inter (com ui-sans-serif, system-ui, -apple-system, Segoe UI)
**Mono Font:** JetBrains Mono (com ui-monospace, SFMono-Regular, Menlo)

**Character:** Inter pequena e firme, com cv11 e ss01 ligados, faz a voz da interface; JetBrains Mono entra só onde o texto é literal da máquina. É o par de um editor de código, sem tipografia de vitrine.

### Hierarchy
- **Headline** (600, 17px, -0.015em): o título da feature, único por tela, cortado com reticências.
- **Title** (600, 13px): cabeçalho de painel (Tarefas, Atividade, Claude) e o percentual ou total de um limite.
- **Body** (400, 13px, 1.45): texto corrente, nomes de fase (a 500), itens de commit e ferramenta.
- **Label** (500, 12px): rótulo de seção da lateral (Branch, Últimos commits, Ferramentas) e texto de pílula; sem caixa alta, sem espaçamento extra.
- **Meta** (400, 12px): horários, legendas, valores de ferramenta, eixo, barra de status, notas.
- **Mono** (400, 12px, -0.01em): hashes, branch, valores do detalhe de consumo.
- **Mono Id** (600, 13px): id da tarefa no bloco; o rótulo da faixa na linha do tempo usa a mesma face a 12px.

### Named Rules
**The Tabular Rule.** Todo número que muda ou se compara (tokens, custo, horário, percentual, duração, à frente e atrás) usa números tabulares, para que colunas e contadores não dancem.

**The Literal-Only Mono Rule.** JetBrains Mono só para o que a máquina escreveria literalmente: hash, branch, id de tarefa, quantidade de tokens. Nunca para rótulo, título ou ênfase.

**The Three-Weight Rule.** Só três pesos existem: 400 para ler, 500 para destacar dentro de uma linha, 600 para títulos, ids e o número principal.

## Layout

Casca de aplicação de altura fixa (100vh, sem rolagem da página) em três faixas: barra superior de 38px, corpo e barra de status de 26px. O corpo tem a lateral fixa de 224px e a área central flexível. A área central empilha, com 10px entre blocos e respiro de 12px por 16px: cabeçalho da feature, linha do fluxo, grade de trabalho. A grade de trabalho tem uma coluna flexível (Tarefas em cima, Atividade ocupando o resto) e uma coluna de 280 a 320px para o painel Claude, com 12px de vão. Cada painel e a lateral rolam por dentro, com barra de rolagem fina na cor de linha forte.

A partir de 1700px de largura, a coluna Claude vai a 360px e a área central respira 16px por 22px, com 14px entre blocos. Abaixo de 1100px, os blocos de tarefa passam de cinco para três por linha. Abaixo de 900px de largura ou 420px de altura, a tela deixa de ser fixa: a página rola, a lateral desce para depois da área central em largura total, a grade vira uma coluna, a linha do fluxo passa a duas linhas de quatro fases, a barra de status quebra linha e o endereço do projeto some.

O ritmo interno é miúdo, em degraus de 3, 4, 6, 8, 10, 12 e 16px. As faixas da linha do tempo dividem a altura disponível entre si, de 14 a 34px cada, com uma coluna de rótulo de 52px.

**The One-Spine Rule.** A linha do fluxo fica sempre logo abaixo do título da feature, em toda a largura da área central. Nada se coloca entre o título e ela.

**The Fixed-Frame Rule.** Da faixa 1350×490 para cima, a tela inteira cabe na janela e quem rola é o painel, nunca a página. Conteúdo que cresce ganha rolagem interna ou divide a altura (como as faixas da linha do tempo), não empurra a barra de status para fora.

## Elevation & Depth

O sistema é plano. A profundidade vem de camadas tonais (shell, lateral, painel, elevado, cada uma um degrau mais clara) e de bordas de 1px. Não há sombra de elevação em nenhum lugar.

O único efeito que parece sombra é o halo de estado: um anel sólido e translúcido, sem desfoque, em volta de um ponto ou nó vivo.

### Shadow Vocabulary
- **Halo do nó atual** (`box-shadow: 0 0 0 4px rgba(217,119,87,.15)`): o nó da fase em andamento na linha do fluxo.
- **Halo ao vivo** (`box-shadow: 0 0 0 3px rgba(76,195,138,.13)`): o ponto "ao vivo" da barra superior.

### Named Rules
**The Tonal-Not-Shadow Rule.** Um bloco sobe de nível trocando de camada tonal e ganhando borda de 1px, nunca com sombra projetada.

## Shapes

Cantos pequenos, em degraus por tamanho: 3px em barras e segmentos, 4px no anel de foco e na barra de rolagem, 5px em linhas de lista e na marca, 6px no chip de branch, 8px nos blocos de tarefa, 10px em painéis e na caixa da linha do fluxo, arredondamento total nas pílulas. Pontos de ferramenta (7px), nós da linha do fluxo (20px) e marcadores da linha do tempo (15px) são círculos. Bordas são de 1px; a tarefa pendente usa borda tracejada e o nó pendente, anel de 1,5px.

Ícones são de traço em grade de 16, traço de 1,5px, pontas e junções arredondadas, sem preenchimento, desenhados a 14px e herdando a cor do texto. O ✓ do nó concluído desce para 12px com traço de 2,2px; o ícone do marcador da linha do tempo, para 11px com traço de 2px.

## Components

### Top Bar
Faixa de 38px no shell, borda inferior de 1px: marca "d" (quadrado laranja de 20px, cantos de 5px, letra em tinta mono), "dev / projeto" a 600 com a barra apagada, e à direita o ponto "ao vivo" e o endereço do projeto como link em laranja de texto.

### Sidebar
Coluna de 224px na cor lateral, borda direita de 1px, rótulos de seção em label apagado.
- **Branch chip:** caixa de cantos de 6px, borda de linha forte, fundo de painel; ícone de branch, nome em mono cortado com reticências e, à direita, à frente e atrás do remoto com setas e números tabulares em texto secundário.
- **Commit list:** linhas de 3px por 6px, cantos de 5px; hash em mono laranja de texto e mensagem cortada em texto secundário; hover em fundo hover.
- **Tools list:** cabeçalho com "Ferramentas" e o resumo à direita ("tudo ok" ou "N pendente"); cada linha com ponto de 7px (verde pronto, amarelo pendência), nome em texto primário e um valor curto de 12px apagado à direita (amarelo quando pendente). O detalhe completo vai no `title`, não na linha.

### Feature Head
Título da feature (headline), metadado apagado (porte e critérios), e à direita a pílula da fase e o próximo passo em texto secundário.
- **Pill:** cápsula de 24px, label a 12px, ícone de 14px. Ativa: halo laranja com texto laranja claro ("Implementação"). Concluída: halo verde com texto verde claro ("Entregue").

### Flow Line (componente-assinatura)
A linha de oito fases numa caixa elevada de cantos de 10px, oito colunas iguais.
- **Nó:** círculo de 20px. Concluído: verde cheio com ✓ em tinta. Atual: anel laranja de 2px, ponto laranja de 8px e halo de 4px. Pendente: anel de 1,5px em linha forte.
- **Trilho:** 2px entre nós; verde depois de fase concluída, linha forte nas pendentes; na fase atual, laranja cobre os primeiros 42% do trecho.
- **Texto:** nome da fase a 500 (pendentes em texto secundário) e uma linha de 12px com horário, progresso ou "—", em laranja de texto na fase atual.
- **Acessibilidade:** lista ordenada com `aria-current="step"` na fase atual.

### Task Tiles
Uma linha de blocos (cinco por linha, três abaixo de 1100px), cantos de 8px, padding de 7px por 10px.
- **Linha 1:** ícone de estado, id em mono id e o escudo do gate à direita.
- **Linha 2:** tokens e tempo em 12px tabular, ou a dependência ("após T3") quando pendente.
- **Feita:** halo verde, borda verde a 30%, ícone e escudo verdes, números em texto secundário.
- **Em andamento:** halo laranja, borda laranja cheia, id e números em laranja de texto.
- **Pendente:** sem fundo, borda tracejada de linha forte, id em texto secundário, ícones apagados.
- O título longo da tarefa fica no `title` do bloco.

### Timeline
Painel "Atividade" com o último evento no cabeçalho ("último: **14:48** gate passou na T2"). Uma faixa por fase ou tarefa (Spec, T1…T5, Entrega), rótulo em mono de 12px a 600 (pendentes em apagado a 500).
- **Trilha:** guia tracejada de 1px na cor de linha e borda esquerda de 1px.
- **Segmento:** barra de 6px, cantos de 3px; concluído em verde a 75%, ativo em laranja cheio, spec em texto secundário a 45%.
- **Marcador de fim:** círculo de 15px recortado no elevado, ícone de 11px: ✓ verde para gate passou, documento neutro para spec aprovada, revisão e merge em verde na entrega.
- **Eixo:** linha de 1px e horários de 12px tabulares, apagados.
- **Agora:** linha vertical de 1px em laranja atravessando todas as faixas, só enquanto a feature está em andamento.

### Claude Panel
Painel da coluna direita, cabeçalho "Claude" com a idade do dado.
- **Limit row:** rótulo à esquerda e percentual em title à direita; barra de 6px (trilho de linha, cantos de 3px) com preenchimento apagado, ou amarelo em alerta; legenda de 12px com o reinício e o tempo restante (amarelo "perto do limite" em alerta).
- **Feature meter:** separado por linha forte: "Esta feature" com total em 600 e "de N" apagado, barra laranja em curso ou verde na entrega, legenda com percentual da estimativa (ou "N% abaixo" em verde claro) e custo equivalente.
- **Disclosure:** "Detalhes do consumo" recolhido por padrão, sob uma linha de 1px; chevron de 14px que gira 90° em 150ms ease-out ao abrir; dentro, listas chave-valor (rótulo apagado, valor em mono secundário à direita) e uma nota de 12px apagada.

### Status Bar
Faixa de 26px no shell, borda superior de 1px, 12px apagado, itens com ícone de 14px e 16px de vão: branch em mono, o que está em curso em laranja de texto, o que foi concluído em verde claro; à direita, os limites em tabular (amarelo em alerta) e há quanto tempo o Claude agiu.

### Focus
Contorno de 2px em laranja, afastado 2px, cantos de 4px, em todo elemento focável.

## Do's and Don'ts

### Do:
- **Do** manter a linha do fluxo logo abaixo do título, com a fase atual acesa em laranja e as concluídas em verde.
- **Do** usar laranja (#d97757, texto #e9a184) só para o que é atual: fase, tarefa, segmento, consumo em curso e a linha "agora".
- **Do** deixar as barras de limite em cinza apagado e passá-las para amarelo só em alerta.
- **Do** manter a tela em 100vh com rolagem interna por painel a partir de 1350×490, e soltar a rolagem da página só abaixo de 900px de largura ou 420px de altura.
- **Do** separar blocos com camada tonal e borda de 1px, cantos de 10px em painéis e 8px em blocos de tarefa.
- **Do** usar números tabulares em todo número que muda ou se compara, e JetBrains Mono só para hash, branch, id e tokens.
- **Do** escrever estados coloridos como par de halo translúcido e texto claro.
- **Do** desenhar ícones de traço 1,5px em grade de 16, a 14px, herdando a cor do texto.

### Don't:
- **Don't** usar laranja em limite, alerta ou decoração; alerta é amarelo, concluído é verde.
- **Don't** usar sombra projetada; o único "brilho" é o halo de estado sem desfoque.
- **Don't** introduzir um segundo acento ou gradiente de marca; o único gradiente é o progresso parcial no trilho da fase atual.
- **Don't** usar mono em rótulos, títulos ou ênfase.
- **Don't** colocar texto pequeno na cor de estado cheia sobre grafite; use a versão clara de texto.
- **Don't** deixar a página rolar na faixa de tela fixa nem rolar na horizontal em largura nenhuma.
- **Don't** levar o aviso "dados de demonstração" para o produto; ele existe só no protótipo.
