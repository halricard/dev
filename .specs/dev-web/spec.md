# dev web: painel do projeto, da spec ao merge
**Tamanho**: complexa · **Status**: aprovada (2026-12-03) - "Aprovar" (revisão 2, substitui a versão de várias aplicações)

## Objetivo
Rodado dentro de um projeto, `dev web` abre no navegador o painel daquele projeto, no estilo de uma IDE e sem rolagem da página. Ele mostra, ao vivo e só para leitura, a feature atual de ponta a ponta: o fluxo da spec ao merge, as tarefas, a linha do tempo, o git, as ferramentas do Claude habilitadas no projeto, os limites de 5 horas e da semana e o consumo da feature contra a estimativa. O mockup aprovado é a referência visual: https://claude.ai/artifact/HjxFjqYGA45p3A4VReNeGD.

## Critérios

### Comando, serviço e acesso
- C1: QUANDO o usuário rodar `dev web` dentro de um projeto com `dev.conf`, O SISTEMA DEVE registrar o projeto em `~/.dev/projects/<nome>`, subir a pilha se preciso, criar um token de uso único válido por 2 minutos em `~/.dev/web/tokens/` (0600) e abrir `https://dev.localhost/<projeto>/login?t=<token>` no navegador, ou imprimir o endereço quando não houver navegador.
- C2: SE `dev web` rodar fora de um projeto, ENTÃO O SISTEMA DEVE parar com a mensagem de projeto ausente e a dica de entrar num projeto.
- C3: QUANDO `dev start` rodar (direto ou pelo `dev up`), O SISTEMA DEVE subir o servidor do painel escutando só no unix socket `~/.dev/services/run/web.sock` (0600, sem porta TCP), e o nginx DEVE servir `https://dev.localhost` por proxy para ele; `dev stop` DEVE encerrá-lo e apagar o socket; `dev status` DEVE mostrá-lo em SERVIÇOS.
- C4: SE o binário do painel não estiver instalado, ENTÃO `dev start` DEVE subir o resto da pilha e `dev status` DEVE indicar `dev install`; SE o servidor estiver parado com o nginx de pé, ENTÃO `https://dev.localhost` DEVE responder uma página de painel fora do ar, com `dev start`.
- C5: SE `dev new` ou `dev init` receber o nome `dev`, ENTÃO O SISTEMA DEVE recusá-lo como nome reservado; SE já houver um projeto `dev` servido, ENTÃO `dev start` DEVE avisar e não gravar o vhost do painel.
- C6: QUANDO o servidor receber em `/<projeto>/login` um token válido, O SISTEMA DEVE apagar o token, gravar um cookie de sessão assinado (`HttpOnly; Secure; SameSite=Strict; Path=/`) válido por 30 dias, com o segredo de `~/.dev/web/secret` (0600), e redirecionar para `/<projeto>`; SE o token for inválido, vencido ou já usado, ENTÃO DEVE responder 403 com a instrução de rodar `dev web`.
- C7: SE uma requisição à API ou ao canal ao vivo vier sem cookie válido, ENTÃO o servidor DEVE responder 401 e a página DEVE mostrar a instrução de rodar `dev web`; sessões no prazo DEVEM continuar valendo depois de reiniciar o servidor.

### Segurança
- C8: SE o cabeçalho `Host` não for exatamente `dev.localhost`, ENTÃO o servidor DEVE responder 421 sem processar a requisição.
- C9: O servidor NÃO DEVE enviar cabeçalho CORS; SE uma requisição à API, ao canal ao vivo ou ao login trouxer `Origin` diferente de `https://dev.localhost`, ENTÃO DEVE responder 403.
- C10: Toda resposta DEVE trazer `Content-Security-Policy: default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'`, `X-Content-Type-Options: nosniff` e `Referrer-Policy: no-referrer`; as fontes vêm embutidas no binário.
- C11: O projeto na rota DEVE ser um nome registrado em `~/.dev/projects`; SE não for, ENTÃO o servidor DEVE responder 404. A API NÃO DEVE aceitar caminho de arquivo como parâmetro e DEVE ignorar symlink que resolve para fora do projeto ou de `~/.dev`.
- C12: QUANDO a página exibir texto vindo de arquivos, do git, dos transcripts ou do provedor, O SISTEMA DEVE exibi-lo como texto, sem interpretar HTML.

### Feature atual e fluxo
- C13: QUANDO o branch atual for `feat/<feature>` e existir `.specs/<feature>/` ou `.specs/features/<feature>/`, O SISTEMA DEVE mostrar essa feature; SENÃO, DEVE mostrar a feature com o evento mais recente no registro de eventos e, sem eventos, a de `spec.md` modificado por último; SE não houver feature, ENTÃO DEVE mostrar o estado vazio com `/dev:spec`.
- C14: O SISTEMA DEVE mostrar no cabeçalho o título do `spec.md`, o tamanho, o número de critérios (ou checks feitos/total depois do fechamento), a fase atual e o que vem a seguir.
- C15: O SISTEMA DEVE mostrar as 8 fases (Spec, Aprovação, Tarefas, Implementação, Revisão, Pull request, CI, Merge), cada uma concluída, atual ou pendente, com o horário ou o resumo dela (por exemplo `T3 · 18 min`, `1 rodada`, `#48`, `4m12`), derivadas do status do `spec.md`, do `tasks.md`, do registro de eventos e do provedor do PR.
- C16: QUANDO a feature for média, sem `tasks.md`, O SISTEMA DEVE marcar a fase Tarefas como não se aplica e mostrar a Implementação sem a contagem de tarefas.

### Tarefas e linha do tempo
- C17: O SISTEMA DEVE mostrar um bloco por tarefa do `tasks.md`, só com o ícone de estado, o id (T1…Tn), o estado do gate e, abaixo, tokens e tempo da tarefa (feita ou atual) ou de quais tarefas ela depende (pendente); a descrição DEVE aparecer só na dica ao passar o mouse.
- C18: O SISTEMA DEVE mostrar a linha do tempo com uma faixa para a spec, uma por tarefa e uma para a entrega (revisão, PR e merge), com barras do início ao fim de cada etapa, uma marca no fim (gate passou, gate falhou, revisão, merge), o eixo de horário, a linha de agora enquanto a feature não foi entregue e o último evento no cabeçalho do painel.
- C19: QUANDO um gate falhar, O SISTEMA DEVE mostrar a marca de falha na faixa da tarefa e o bloco da tarefa com o gate em vermelho até o próximo gate passar.

### Registro de eventos
- C20: QUANDO alguém rodar `dev event <tipo> [--feature f] [--task Tn] [--ref r]`, O SISTEMA DEVE acrescentar uma linha JSON com horário, projeto, feature, tipo, tarefa e referência em `~/.dev/events/<projeto>/<feature>.jsonl`, nos tipos `spec.started`, `spec.approved`, `tasks.approved`, `task.started`, `gate.passed`, `gate.failed`, `task.done`, `checks.done`, `review.started`, `review.done`, `pr.opened`, `ci.passed`, `ci.failed`, `pr.merged`; SE o tipo for outro, ENTÃO DEVE parar com a lista de tipos.
- C21: A skill `spec` DEVE chamar `dev event` em cada marco do fluxo, e `dev pr` DEVE gravar `pr.opened`, `ci.passed` ou `ci.failed` e `pr.merged` quando os observar.
- C22: SE faltar evento de um marco, ENTÃO O SISTEMA DEVE completar pelo git (o commit que marcou `[x]` numa tarefa no `tasks.md` dá o fim dela e o início da seguinte) e pelo provedor do PR.

### Git e ferramentas
- C23: O SISTEMA DEVE mostrar na lateral o branch atual, quantos commits está à frente e atrás do remoto e os 3 últimos commits (hash e assunto).
- C24: O SISTEMA DEVE mostrar as ferramentas do Claude que valem para o projeto atual: `dev`, `rtk`, `caveman`, `context7` e `playwright` quando selecionadas no `dev claude`; `impeccable` quando selecionada e o projeto tiver `PRODUCT.md`, ou em amarelo com "falta /impeccable init" quando faltar; e só a ferramenta do provedor do PR do projeto (`gh` ou `az`, pelo `GIT_PROVIDER` do `dev.conf` ou de `~/.dev/config`).
- C25: Cada ferramenta DEVE ter um ponto verde ou amarelo, o nome e um valor curto: uso na feature (vezes que a skill ou o servidor MCP foi chamado), tokens poupados pelo `rtk` no projeto, o PR aberto, ou o que falta; o detalhe na dica; e o título da seção DEVE resumir quantas estão pendentes.
- C26: QUANDO `dev claude status --json` rodar, O SISTEMA DEVE imprimir, para cada componente, id, se está selecionado, estado (`ok`, `warn`, `fail`, `off`), versão, detalhe e dica, sem mudar nada; SE o dev não conseguir confirmar um login (como o do Context7), ENTÃO o estado DEVE ser `warn` com o detalhe "login não confirmado".

### Claude: limites e consumo
- C27: QUANDO o usuário rodar `dev claude install` com o componente `dev`, O SISTEMA DEVE configurar a status line do Claude Code com `dev claude statusline`, guardando a status line que já existia; esse comando DEVE gravar `rate_limits` com o horário em `~/.dev/claude/rate-limits.json` (troca atômica) e repassar a mesma entrada à status line anterior, devolvendo a saída dela sem mudança.
- C28: QUANDO o componente `dev` for removido, O SISTEMA DEVE devolver a status line anterior; SE outra ferramenta trocar a status line depois, ENTÃO `dev claude doctor` e o painel DEVEM avisar que os limites deixaram de ser capturados, com o comando que reinstala.
- C29: O SISTEMA DEVE mostrar a janela de 5 horas e a semana, cada uma com a porcentagem usada, a barra e o horário de reinício; a barra DEVE ficar amarela e mostrar "perto do limite" a partir de 80%, e vermelha a partir de 95%.
- C30: SE o arquivo de limites não existir, o Claude Code não mandar `rate_limits` (uso por API) ou a leitura tiver mais de 10 minutos, ENTÃO o painel DEVE mostrar, conforme o caso, "limites indisponíveis" com o motivo, ou o último valor com "sem sessão ativa há X"; SE o horário de reinício já passou, ENTÃO DEVE mostrar a janela como reiniciada.
- C31: O SISTEMA DEVE somar o uso de tokens da feature a partir dos transcripts do Claude Code do projeto (`~/.claude/projects/<pasta>/*.jsonl` e os de subagentes), na janela da feature (do `spec.started` ao `pr.merged` ou agora), sem contar duas vezes a mesma mensagem (pelo id da mensagem).
- C32: O SISTEMA DEVE mostrar "Esta feature" com os tokens usados contra a estimativa, a barra (laranja em andamento, verde depois do merge) e o custo equivalente em USD; depois do merge, DEVE mostrar quanto ficou acima ou abaixo da estimativa.
- C33: A estimativa DEVE ser a média de tokens por tarefa das features entregues do mesmo tamanho no projeto, vezes o número de tarefas; sem features do mesmo tamanho, a de qualquer tamanho; sem histórico, "sem estimativa". QUANDO uma feature tiver merge, O SISTEMA DEVE gravá-la no histórico do projeto em `~/.dev/web/<projeto>/history.json`.
- C34: O custo equivalente DEVE sair de uma tabela de preços por modelo versionada no dev, com a fonte e a data; SE o modelo não estiver na tabela, ENTÃO o custo daquela parte DEVE aparecer como "—"; o rótulo DEVE dizer "equivalente".
- C35: QUANDO o usuário abrir "Detalhes do consumo", O SISTEMA DEVE mostrar tokens por fase, por tipo (cache lido, cache gravado, saída, entrada), sessões e subagentes, o custo estimado e de onde vem a estimativa; a seção DEVE vir fechada.

### Ao vivo
- C36: QUANDO `spec.md`, `tasks.md`, o registro de eventos, o branch ou os commits mudarem, O SISTEMA DEVE atualizar a página aberta em até 2 segundos; o consumo e os limites, em até 10 segundos; o estado do PR e do CI, consultando o provedor a cada 60 segundos enquanto houver PR aberto.
- C37: SE o canal ao vivo cair, ENTÃO a página DEVE mostrar "desconectado", tentar reconectar e, ao voltar, buscar o estado inteiro de novo.

### Layout
- C38: ENQUANTO a janela tiver pelo menos 900×420 px, a página NÃO DEVE rolar: barra superior, lateral, cabeçalho, fluxo, tarefas, linha do tempo, painel Claude e barra de status cabem na janela, e só a lista de commits, a de ferramentas e a linha do tempo podem encolher ou rolar por dentro; abaixo disso, a página empilha e rola.
- C39: As cores DEVEM seguir o `DESIGN.md`: laranja do Claude para o que é atual, verde para o concluído, amarelo só para alerta e vermelho só para falha.

### Build, portão e documentação
- C40: QUANDO `tools/build-runtimes.sh web` rodar, O SISTEMA DEVE compilar a página e o binário estático (`CGO_ENABLED=0`) com a página e as fontes embutidas, empacotar em `runtimes/web/` e gravar a versão e o sha256 no manifesto e no `SHA256SUMS`; `dev install` DEVE extrair conferindo o sha256.
- C41: `tools/check.sh` DEVE rodar `gofmt -l`, `go vet`, `go test` do backend e a checagem de tipos da página; SE faltar Go ou Node, ENTÃO DEVE falhar dizendo o que instalar.
- C42: `dev web`, `dev event` e `dev claude statusline` DEVEM constar na ajuda, no `README.md`, no `USERGUIDE.html` e no `CLAUDE.md`, que registra o formato do `spec.md`, do `tasks.md` e do registro de eventos como contrato lido pelo painel.

## Fora do escopo
- Terminal embutido, chat próprio e ações pela página (`up`, `test`, `pr`, marcar tarefas).
- Ver outros projetos na mesma página: cada projeto abre pelo próprio `dev web`.
- Lista de features do projeto na página: só a atual.
- PWA, notificações do sistema e acesso por outra máquina.
- Limites pela API de uso do OAuth do Claude (não documentada) ou por credenciais do usuário.

## Suposições e decisões
| Item | Escolha | Motivo | Origem |
|---|---|---|---|
| Escopo | um projeto por página, aberto por `dev web` dentro dele, em `https://dev.localhost/<projeto>` | o usuário não quer várias aplicações na tela | usuário |
| Visual | padrão da categoria (painel escuro de IDE) no nível do Linear, laranja do Claude `#D97757` como primária, verde para finalizado | escolha do usuário na rodada de direção e no ajuste de paleta | usuário |
| Layout | altura fixa, sem rolagem da página a partir de 900×420; referência: mockup aprovado | pedido de caber na primeira dobra de um notebook | usuário |
| Tarefas e atividade | só ícones e ids; descrição na dica; atividade como linha do tempo | pedido de menos texto e melhor distribuição | usuário |
| Claude | limites, consumo da feature e estimativa visíveis; o resto em "Detalhes do consumo", fechado | mostrar o que interessa | usuário |
| Git | branch, à frente/atrás e os 3 últimos commits | pedido de menos informação | usuário |
| Ferramentas | só as que valem para o projeto atual (provedor do PR do `dev.conf`, impeccable só com `PRODUCT.md`) | se o projeto usa az, gh não aparece | usuário |
| Consumo | tokens e custo equivalente em USD, rotulado | quem usa assinatura não paga por token | usuário |
| Estimativa | histórico do projeto por tamanho e número de tarefas | decidido na análise | usuário |
| Interação | só acompanha | o trabalho segue no terminal | usuário |
| Marcos da linha do tempo | registro de eventos do dev (`dev event`), gravado pela skill `spec` e pelo `dev pr`, com o git como reserva | preciso e inclui gates que falharam | usuário |
| Limites de 5 h e semana | status line do dev que grava o `rate_limits` do Claude Code e repassa a entrada à status line que já existia (hoje, a do Orca) | é a fonte oficial documentada; não mexe no que o terminal mostra | delegado |
| Backend | Go no WSL atrás do nginx do dev, por unix socket; página React | decidido na análise | usuário |
| Distribuição | binário em `runtimes/` com sha256 | quem instala não precisa de Go nem Node | usuário |
| Sessão | cookie assinado de 30 dias | não exigir `dev web` a cada `dev start` | usuário |
| Fontes da página | Inter e JetBrains Mono embutidas no binário | a CSP não permite buscar fontes de fora | Claude |
| Feature sem branch próprio | a com evento mais recente; sem eventos, a de `spec.md` mais recente | na fase de spec ainda se está no branch base | Claude |
| Janela da feature nos transcripts | do `spec.started` ao `pr.merged`, filtrada pelo diretório do projeto | a spec é escrita antes de o branch existir | Claude |
| Eventos | em `~/.dev/events/<projeto>/<feature>.jsonl`, fora do git | PR e merge acontecem depois do último commit | Claude |
| Uso por ferramenta | contado nos transcripts pelo nome da chamada (skill, servidor MCP, subagente) | é onde o Claude Code registra | Claude |
| Economia do rtk | `rtk gain --project --format json`, por projeto | o rtk não separa por branch | Claude |
| Tabela de preços | arquivo versionado no dev, atualizado à mão | não há fonte oficial em máquina | Claude |

## Design

### O que muda e onde
| Parte | Onde | Mecanismo |
|---|---|---|
| Backend | `web/` (módulo Go): `internal/project` (spec, tasks, fases, git), `internal/events` (registro e reserva pelo git), `internal/claude` (transcripts, uso por fase e ferramenta, estimativa, histórico, preços, limites), `internal/tools` (`dev claude status --json`, regras do projeto, `rtk gain`), `internal/pr` (gh e az, consulta a cada 60 s), `internal/server` (Host, Origin, cabeçalhos, login, sessão, API, SSE), `internal/watch` (fsnotify) | binário único com página e fontes embutidas (`go:embed`), recebe `--home ~/.dev` e `--socket` |
| Página | `web/ui/` (Vite, React, TypeScript) | uma rota `/<projeto>`; busca `GET /api/<projeto>/state` e assina `GET /api/<projeto>/events` (SSE); layout e tokens do `DESIGN.md` |
| `dev web` | `lib/web.sh` | registra o projeto, sobe a pilha, grava o token e abre o navegador |
| `dev event` | `lib/event.sh` | valida o tipo, acrescenta a linha JSON com `flock` |
| Status line | `lib/claude/dev.sh` (`claude_dev_install`, `_remove`, `_check`) e `dev claude statusline` | guarda a status line anterior no estado do `dev claude`, grava `rate-limits.json` e repassa a entrada |
| `dev claude status --json` | `lib/claude.sh` | reaproveita `CHECK_STATE`, `CHECK_DETAIL` e `CHECK_HINT` de cada componente |
| Skill `spec` e `dev pr` | `claude-plugin/skills/spec/SKILL.md`, `lib/pr.sh` | chamam `dev event` nos marcos; plugin com versão nova |
| Serviço e vhost | `lib/services.sh` (`start_web`), `lib/config.sh` (`web.conf`) | modelo do Mailpit; `proxy_pass http://unix:…/web.sock`; SSE sem buffer; `error_page 502` |
| Runtime e portão | `tools/build-runtimes.sh web`, `runtimes/manifest.sh`, `lib/runtime.sh`, `tools/check.sh` | igual ao PHP e ao nginx |

### Estado que a API devolve
`GET /api/<projeto>/state`: projeto; feature (título, tamanho, critérios, checks, fase, a seguir); fases (8, com estado e resumo); tarefas (id, estado, gate, tokens, tempo, dependências, título); linha do tempo (faixas, segmentos, marcas, eixo, agora, último evento); git (branch, à frente, atrás, commits); ferramentas (id, estado, valor, detalhe); claude (limites com idade e motivo, feature com tokens, estimativa, custo, delta, detalhes); atualizado em.

### Riscos
- `rate_limits` é experimental na status line do Claude Code e só existe para assinatura; o formato pode mudar. O leitor tolera campos ausentes e mostra "indisponível".
- Outras ferramentas que reescrevem a status line (o Orca, por exemplo) podem tirar a do dev; o `doctor` e o painel avisam.
- O formato dos transcripts do Claude Code não é contrato público; o leitor ignora linhas que não entende e tem testes com exemplos reais.
- O formato do `spec.md`, do `tasks.md` e do registro de eventos vira contrato entre a skill `spec` e o painel.
- Go e Node passam a ser exigidos de quem mantém o dev; cada versão do painel acrescenta um tarball ao git.

## Checks
| Critério | Teste | Comando | Resultado |
|---|---|---|---|
| C1–C5 | `dev web` dentro e fora de projeto, token, socket, status, fora do ar, nome reservado | `./tools/test.sh tests/web.bats` | |
| C6–C12 | login, sessão, Host, Origin, CORS, CSP, projeto registrado, symlink | `cd web && go test ./internal/server/...` | |
| C12 | tarefa com `<img src=x onerror=alert(1)>` no título aparece literal | Playwright em `https://dev.localhost/<projeto>` | |
| C13–C16 | feature atual pelo branch e sem branch, cabeçalho, 8 fases, média sem tarefas | `cd web && go test ./internal/project/...` | |
| C17–C19 | blocos de tarefa, faixas, marcas, agora, gate falho | `cd web && go test ./internal/project/... ./internal/events/...` e Playwright | |
| C20–C22 | `dev event` válido e inválido; skill e `dev pr` gravam eventos; reserva pelo git | `./tools/test.sh tests/event.bats tests/pr.bats` e `cd web && go test ./internal/events/...` | |
| C23 | branch, à frente/atrás, 3 commits | `cd web && go test ./internal/project/...` | |
| C24–C26 | regras por projeto, valores, `--json` | `./tools/test.sh tests/claude.bats` e `cd web && go test ./internal/tools/...` | |
| C27–C28 | status line instalada, encadeada, devolvida, troca detectada | `./tools/test.sh tests/claude.bats` | |
| C29–C30 | limites, 80% e 95%, indisponível, sem sessão, reiniciada | `cd web && go test ./internal/claude/...` e Playwright | |
| C31–C35 | soma sem duplicar, janela, estimativa, histórico, preços, detalhes fechados | `cd web && go test ./internal/claude/...` e Playwright | |
| C36–C37 | atualização em 2 s e 10 s, consulta do PR, desconectado | `cd web && go test ./internal/watch/... ./internal/pr/...` e Playwright com `dev stop`/`dev start` | |
| C38–C39 | sem rolagem em 1350×490, 1366×657 e 1920×960; empilha em 390×844; cores | Playwright nos quatro tamanhos | |
| C40–C41 | tarball, manifesto, instalação, portão | `./tools/test.sh tests/build_runtimes.bats` e `./tools/check.sh` | |
| C42 | ajuda e documentação | `./tools/test.sh tests/commands.bats` e `grep -n 'dev web' README.md USERGUIDE.html CLAUDE.md` | |
