# Fluxo amarrado do /dev:spec até o pull request
**Tamanho**: complexa · **Status**: concluída (2026-12-03, C1–C44) · C35–C42 aprovados (2026-12-03) - "Aprovar" · aprovada (2026-12-03) - "aprovo. mas preciso documentar o login no az para que você ajuste o USERGUIDE e as mensagens do install e comandos de configuração do pr, caso precise."

## Objetivo
Um pedido no `/dev:spec` vai, sem intervenção além das perguntas e das aprovações em menu, de medir até o pull request: medir, perguntar, spec, tarefas, gate e commits, review por um subagente de sessão limpa e PR no GitHub (`gh`) ou no Azure DevOps (`az`), em rascunho, pronto para revisão ou com merge automático. O `dev claude install` passa a deixar o usuário escolher os componentes opcionais e o padrão do PR da máquina; o `dev pr setup` grava o do projeto.

## Critérios

### Seleção de componentes no install
- C1: QUANDO o usuário rodar `dev claude install` num terminal, sem `--component` nem `--all`, O SISTEMA DEVE mostrar `dev`, `playwright` e `gh` como obrigatórios e um menu para marcar `impeccable`, `rtk`, `caveman`, `context7` e `az`, com a seleção gravada já marcada.
- C2: QUANDO a seleção for confirmada, O SISTEMA DEVE gravá-la em `~/.dev/claude/` e instalar só os componentes selecionados.
- C3: ENQUANTO um opcional não estiver selecionado, `dev claude status`, `doctor` e `update` DEVEM mostrá-lo como "não selecionado", sem contá-lo como falha nem no próximo passo.
- C4: SE não houver seleção gravada, ENTÃO O SISTEMA DEVE considerar selecionados os obrigatórios e os opcionais que o dev já instalou nesta máquina.
- C5: QUANDO vier `--all`, O SISTEMA DEVE selecionar todos; QUANDO vier `--component a,b` no install, DEVE instalar esses e acrescentá-los à seleção; no uninstall, DEVE tirá-los da seleção.
- C6: QUANDO o bloco do dev no `~/.claude/CLAUDE.md` for gravado, O SISTEMA DEVE incluir as linhas do Context7, do Impeccable e do Playwright só se o componente estiver selecionado.

### Componente az
- C7: QUANDO o `az` estiver selecionado e faltar, O SISTEMA DEVE, com confirmação, adicionar o repositório apt da Microsoft, instalar o `azure-cli` e a extensão `azure-devops`, e registrar `preexisting=1` se o `az` já existia.
- C8: QUANDO conferir o `az`, O SISTEMA DEVE dizer se ele falta, se falta a extensão `azure-devops` ou se falta login (sem token do Azure DevOps por `az account get-access-token` e sem `AZURE_DEVOPS_EXT_PAT`; o `az account show` passa com um token revogado), com o comando que resolve (`az login --use-device-code --allow-no-subscriptions`); o login é sempre manual.
- C9: QUANDO o `az` for removido, O SISTEMA DEVE tirar só o que o dev instalou; um `az` que já existia fica.

### Padrão do PR
- C10: QUANDO o install rodar num terminal, O SISTEMA DEVE perguntar o padrão da máquina para `GIT_PROVIDER` (github, azure), `GIT_REMOTE`, `GIT_BASE` e `PR_MODE` (draft, ready, auto), com o valor atual (ou `origin`, `main` e `draft`) como resposta padrão, e gravar em `~/.dev/config`.
- C11: QUANDO o padrão escolhido for `azure`, O SISTEMA DEVE selecionar o componente `az`.
- C12: QUANDO o usuário rodar `dev pr setup` num projeto com `dev.conf`, O SISTEMA DEVE perguntar as quatro chaves em menus, sugerindo o provedor e o remoto detectados pelos remotos do git (`github.com` → github; `dev.azure.com`, `ssh.dev.azure.com` ou `*.visualstudio.com` → azure) e o padrão da máquina, e gravá-las no `dev.conf`.
- C13: QUANDO `dev pr setup` vier com `--provider`, `--remote`, `--base` e `--mode`, O SISTEMA DEVE gravar sem perguntar (uso sem terminal, como pelo Claude Code).
- C14: SE o remoto escolhido não existir ou não for do provedor escolhido, ENTÃO `dev pr setup` DEVE parar com erro, sem gravar.
- C15: SE não houver `dev.conf`, ENTÃO `dev pr` e `dev pr setup` DEVEM parar com a mensagem de projeto ausente.
- C34: QUANDO `dev pr setup` gravar `azure` e o `az` estiver instalado sem estar selecionado, O SISTEMA DEVE marcá-lo na seleção do `dev claude`, registrado como um `az` que já existia; SE o `az` não estiver instalado, ENTÃO não marca e só avisa como instalar.
- C35: QUANDO `dev pr doctor` rodar num projeto, O SISTEMA DEVE mostrar uma linha por item (chaves do `dev.conf` ou da máquina; remoto existente e do provedor; ferramenta e extensão; login; acesso ao remoto por `git ls-remote` sem pedir senha, com `BatchMode=yes`; base existente no remoto), cada problema com o comando que resolve, e sair com erro se houver problema.
- C36: SE o SSH recusar a chave, ENTÃO `dev pr doctor` e `dev pr` DEVEM dizer a chave do host (pelo `~/.ssh/config`) e a causa: com senha e sem agente; com senha e fora do agente; sem senha (ou já no agente), com a pública não cadastrada no provedor.
- C37: QUANDO `dev pr doctor --fix` rodar num terminal, O SISTEMA DEVE consertar, nessa ordem, as chaves faltando (`dev pr setup`), a ferramenta faltando (`dev claude install --component gh|az`), o login (`gh auth login` ou `az login --use-device-code --allow-no-subscriptions`) e o agente e a chave SSH (sobe o agente em `~/.ssh/agent.sock` se nenhum responder e roda o `ssh-add` da chave do host), e conferir tudo de novo no fim.
- C38: SE `dev pr doctor --fix` rodar sem terminal, ENTÃO O SISTEMA DEVE só conferir, sem mudar nada, e indicar o terminal (no Claude Code, `! dev pr doctor --fix`).
- C39: QUANDO o agente SSH do shell não responder e o de `~/.ssh/agent.sock` responder, `dev pr` e `dev pr doctor` DEVEM usar o de `~/.ssh/agent.sock`.
- C40: QUANDO o push do `dev pr` falhar, O SISTEMA DEVE mostrar a linha do git com a causa e, se for chave SSH recusada, a dica do C36.
- C41: QUANDO `dev pr` parar por ferramenta, login ou push, O SISTEMA DEVE indicar `dev pr doctor --fix`.
- C42: O `dev doctor` NÃO DEVE conferir pull requests (substitui o C24): cada doctor fica no seu contexto (`dev doctor`, `dev claude doctor`, `dev pr doctor`).
- C43: QUANDO conferir o login do `az` (no `dev pr`, no `dev pr doctor` e no `dev claude`), O SISTEMA DEVE pedir um token do Azure DevOps (`az account get-access-token`), para que um login revogado ou expirado pare antes do push, com o comando de login.
- C44: SE o `az` falhar ao abrir o PR, ENTÃO O SISTEMA DEVE mostrar a linha de erro do `az`, o comando de login quando o erro for de login (`AADSTS`), indicar `dev pr doctor --fix` e dizer que o push já foi feito.

### dev pr
- C16: QUANDO o usuário rodar `dev pr --title <t> --body-file <f>` num branch que não é o base, O SISTEMA DEVE fazer push do branch para `GIT_REMOTE` e abrir o PR para `GIT_BASE` no provedor, como rascunho em `draft` e pronto em `ready`, e imprimir a URL.
- C17: QUANDO faltar chave no `dev.conf`, O SISTEMA DEVE usar a de `~/.dev/config`; SE faltar nas duas, ENTÃO DEVE parar indicando `dev pr setup`.
- C18: SE o branch atual for o base, ou a árvore tiver mudança sem commit, ENTÃO `dev pr` DEVE parar sem push.
- C19: SE já houver PR aberto do branch para o base, ENTÃO `dev pr` DEVE fazer o push, não abrir outro e imprimir a URL do existente.
- C20: SE o `gh` ou o `az` (com a extensão) faltar ou estiver sem login, ENTÃO `dev pr` DEVE parar antes do push, com o comando que resolve.
- C21: QUANDO `PR_MODE=auto`, O SISTEMA DEVE abrir o PR pronto, esperar o CI (se houver), fazer o merge com merge commit, apagar o branch no remoto e no local, mudar para o base e rodar `git pull --ff-only`.
- C22: SE o CI falhar, o tempo de espera acabar ou o provedor recusar o merge (proteção, conflito), ENTÃO O SISTEMA DEVE parar com o motivo e a URL, mantendo o PR aberto e o branch local; nunca com `--admin` ou bypass de política.
- C23: SE o corpo passar do limite de descrição do Azure DevOps, ENTÃO O SISTEMA DEVE cortá-lo no limite, com aviso.

### dev doctor
- C24 (substituído pelo C42): QUANDO `dev doctor` rodar num projeto com `GIT_PROVIDER`, O SISTEMA DEVE avisar se a ferramenta do provedor (`gh` ou `az` com a extensão) falta ou está sem login, com o comando que resolve.

### Skill e revisor
- C25: QUANDO a spec ou as tarefas estiverem prontas para aprovação, a skill DEVE perguntar por menu (Aprovar / Ajustar); Aprovar grava o status e segue sem outra parada.
- C26: QUANDO a execução começar no branch principal, a skill DEVE criar `feat/<feature>` sem perguntar.
- C27: QUANDO a última tarefa passar no gate num projeto com `dev.conf`, a skill DEVE chamar o subagente revisor do plugin com o caminho da spec e o base; achados viram um commit de correção, com gate; depois de 2 rodadas com achados, para e mostra.
- C28: QUANDO o review passar, a skill DEVE chamar `dev pr` com o título e o corpo tirados da spec (objetivo, critérios e checks) e mostrar a URL.
- C29: SE não houver `dev.conf`, ENTÃO a skill DEVE terminar no fechamento (checks e status), dizendo que review e PR exigem um projeto do dev.
- C30: O revisor DEVE rodar em sessão própria, só com ferramentas de leitura, e devolver os achados com arquivo, linha, critério e gravidade.
- C31: A skill DEVE declarar em `allowed-tools` os comandos do fluxo (`dev test`, `dev lint`, `dev pr`, `git` de leitura, add, commit, switch e push), para rodar sem pedido de permissão.

### Ajuda e documentação
- C32: QUANDO o usuário pedir `dev help`, `dev pr --help` ou `dev claude help`, O SISTEMA DEVE mostrar `dev pr`, `dev pr setup`, os modos e a seleção de componentes.
- C33: O `USERGUIDE.html` e o `README.md` DEVEM documentar a seleção do install, o `dev pr` e o login do Azure DevOps (`az login --use-device-code --allow-no-subscriptions`, a escolha do tenant e o `az devops configure --defaults` opcional), e as mensagens do install, do `dev claude doctor`, do `dev pr` e do `dev pr setup` DEVEM indicar esse comando quando faltar login.

## Fora do escopo
- Aprovar o próprio PR ou contornar proteção de branch e políticas.
- GitLab, Bitbucket e outros provedores.
- Corrigir CI depois do PR (fica com o `/steward`, digitado pelo usuário).
- Revisores, work items do Azure e labels no PR.
- Review e PR fora de projeto com `dev.conf`.
- Perguntas do PR no `dev init` e no `dev new`.
- `--fix` no `dev doctor` e no `dev claude doctor`.
- Credencial HTTPS do git (PAT) no `dev pr doctor`.

## Suposições e decisões
| Item | Escolha | Motivo | Origem |
|---|---|---|---|
| Projeto sem `dev.conf` | Passos 1 a 5 valem; review e PR exigem `dev.conf` | Review e PR dependem das chaves do projeto; sem gambiarra fora de projeto do dev | usuário |
| Aprovação da spec e das tarefas | Menu Aprovar / Ajustar; depois o fluxo segue sozinho até o PR | O usuário só intervém nas perguntas | usuário |
| Branch | Criado sozinho (`feat/<feature>`) | Sem parada para propor | usuário |
| Momento do review | Só no fim, antes do push, sobre `git diff $(git merge-base <base> HEAD)..HEAD` | Vê a feature inteira, uma revisão só; cada tarefa já passou no gate | usuário |
| Revisor | Subagente do plugin (`claude-plugin/agents/`), sessão limpa, somente leitura | Revisa sem o viés de quem escreveu | usuário |
| Correções do review | Um commit a mais, com novo gate; no máximo 2 rodadas | Nada é publicado antes de passar | usuário |
| Provedor do PR | `GIT_PROVIDER=github` (gh) ou `azure` (az + azure-devops) | Escolha explícita resolve projeto com os dois remotos | usuário |
| Chaves | `GIT_PROVIDER`, `GIT_REMOTE`, `GIT_BASE`, `PR_MODE` | O `dev.conf` vai para o git: o time herda | usuário |
| Padrão da máquina | As quatro chaves em `~/.dev/config`, perguntadas no `dev claude install`; a do projeto prevalece | Decidir uma vez por máquina | usuário |
| Gravação no projeto | `dev pr setup`, com menus e detecção pelos remotos; `init` e `new` não mudam | Comando próprio, muda quando quiser | usuário |
| `az` no `dev pr setup` | Projeto `azure` com o `az` instalado marca o `az` na seleção; sem o `az`, não marca e avisa | "Só selecionar o que tem instalado. Se não está instalado, como vou selecionar?" | usuário |
| Modos do PR | `draft`, `ready`, `auto` | Pedido do usuário | usuário |
| Modo `auto` | PR pronto, espera o CI, merge, base local atualizado | Os repositórios do usuário não têm aprovador configurado; sem aprovação obrigatória, o merge é direto | usuário |
| Proteção no `auto` | Nunca contorna; se o provedor recusar o merge, para e avisa | Contornar regra não é do dev | suposição |
| Merge no `auto` | Merge commit | Mantém um commit por tarefa, como o histórico do repositório | usuário |
| Branch depois do merge | Apaga no remoto e no local | Evita branch velho | usuário |
| Seleção no install | Obrigatórios: `dev`, `playwright`, `gh`; opcionais: `impeccable`, `rtk`, `caveman`, `context7`, `az` | O usuário instala só o que usa | usuário |
| Componente `az` | apt da Microsoft, `azure-cli`, extensão `azure-devops`; login manual | Mesmo molde do `gh` | usuário |
| Seleção guardada | Em `~/.dev/claude/selection`; instalações existentes migram com o que já está instalado | Opcional não marcado não é falha | usuário |
| Instruções condicionais | Bloco do `CLAUDE.md` gerado pela seleção; a skill, que é fixa, diz "se disponível" | Não mandar usar o que não existe | usuário |
| `--component` no install | Instala e acrescenta à seleção; no uninstall, tira | Coerente com o menu | suposição |
| Opcional desmarcado no menu | O install remove o que o dev instalou dele, no plano e com a confirmação | Desmarcar e continuar instalado confunde | suposição |
| `--yes` ou `--plan` no install | Pulam o menu e usam a seleção gravada | Sem pergunta quando o usuário já confirmou ou só simula | suposição |
| Testes do `upgrade` | Versão nova fictícia `88.0.0` no lugar de `4.13.0`, que virou a fixada | Quatro testes já falhavam no `main` | suposição |
| Provedor azure no install | Seleciona o `az` | Sem ele o PR não sai | suposição |
| Sem terminal (Claude Code) | `dev pr setup` com flags; a skill pergunta por menu e passa as flags | O Bash do Claude Code não tem terminal | suposição |
| Padrão sugerido do `PR_MODE` | `draft` | O mais seguro para quem não escolheu | suposição |
| Espera do CI | Até 30 minutos (`PR_WAIT`, em minutos, opcional no `dev.conf`) | CI típico cabe; não prende a sessão para sempre | suposição |
| Título e corpo do PR | Título do `# ` da spec; corpo com objetivo, critérios e checks | A spec já é o resumo da feature | suposição |
| Modelo do revisor | `inherit` (o mesmo da sessão) | Sem custo de decisão; dá para mudar no frontmatter | suposição |
| Permissões | `allowed-tools` no frontmatter da skill, com cada regra de `git` também na forma `rtk git` | O hook do RTK reescreve `git …` para `rtk git …` sem decidir a permissão (conferido com `rtk hook claude`); o `dev` ele não reescreve | usuário |
| URL do PR | Mostrada, não gravada no `spec.md` | Gravar depois do PR suja a árvore (no `auto`, já no base); retomar é rodar o `dev pr` de novo, que reaproveita o PR aberto | suposição |
| Corpo do PR | Arquivo fora do projeto (`mktemp`) | O `dev pr` recusa árvore com mudança sem commit | suposição |
| `dev doctor` do projeto | Sem seção de PR (substitui a decisão anterior) | Cada doctor no seu contexto: "ou o dev doctor varre tudo ou fica tudo separado" | usuário |
| `dev pr doctor` | Confere chaves, remoto, ferramenta, login, acesso e base; `--fix` conserta chaves, ferramenta, login e agente/chave SSH | Pedido de um conserto pelo dev depois do push recusado por chave com senha sem agente | usuário |
| Login do `az` | `az account get-access-token` para o recurso do Azure DevOps, no lugar do `az account show` | No portal, o token revogado por troca de senha (AADSTS50173) passou no doctor e só falhou no `az repos pr create`, depois do push | usuário ("faça o que for melhor recomendado") |
| `--fix` sem terminal | Só confere e indica `! dev pr doctor --fix` | Senha, login e sudo precisam do usuário | usuário |
| Agente em `~/.ssh/agent.sock` | O `dev pr` usa esse agente quando o do shell não responde | O shell do Claude Code não herda o agente do terminal | suposição |
| `~/.bashrc` | O dev não mexe; só indica o `export SSH_AUTH_SOCK` | O shell é do usuário | suposição |
| Login do Azure DevOps | `az login --use-device-code --allow-no-subscriptions`: código no navegador do Windows; contas só com acesso ao tenant, sem assinatura | Formato que funcionou na máquina do usuário, no WSL | usuário |
| Padrões do `az devops configure` | Opcionais; o `dev pr` passa organização, projeto e repositório tirados do remoto | Funciona com mais de uma organização | suposição |
| Exemplos na documentação | Nomes genéricos (`<organização>`, `<projeto>`), nunca os da organização do usuário | Repositório público | suposição |

## Design

**`lib/pr.sh` (novo), `dev pr` no despachante.** `cmd_pr` com `setup` e o padrão `create`. `pr_conf <chave>` resolve `dev.conf` → `~/.dev/config`. `pr_provider_of_url` classifica um remoto. `pr_azure_parts` tira organização, projeto e repositório da URL (`https://dev.azure.com/o/p/_git/r`, `git@ssh.dev.azure.com:v3/o/p/r`, `https://o.visualstudio.com/p/_git/r`) e os passa explícitos ao `az` (`--organization`, `--project`, `--repository`), sem depender do `az devops configure`. Cada provedor tem `pr_<provedor>_ready` (ferramenta e login), `_find` (PR aberto do branch), `_create`, `_wait` e `_merge`:
- GitHub: `gh pr create --base --head --title --body-file [--draft]`; `gh pr checks --watch` (sem checks conta como passou); `gh pr merge --merge --delete-branch`.
- Azure: `az repos pr create --source-branch --target-branch --title --description [--draft true]`; espera pelo status das políticas do PR; `az repos pr update --status completed --delete-source-branch true` (sem squash) e consulta até `completed`.
- Fim do `auto`: `git switch <base>`, `git pull --ff-only`, `git branch -d <feature>`.

**`lib/claude/az.sh` (novo)** no molde do `gh.sh`: chave em `/etc/apt/keyrings`, lista `packages.microsoft.com/repos/azure-cli`, `azure-cli`, `az extension add --name azure-devops`; check por `az version`, `az extension show` e `az account get-access-token --resource 499b84ac-1321-427f-aa17-267ca6975798` (o Azure DevOps) ou `AZURE_DEVOPS_EXT_PAT`.

**Seleção (`lib/claude.sh`).** `CLAUDE_REQUIRED=(dev playwright gh)`, `CLAUDE_OPTIONAL=(impeccable rtk caveman context7 az)`, `CLAUDE_COMPONENTS` passa a ser a soma. `claude_selection` lê `~/.dev/claude/selection` (ou deriva do estado, C4); `claude_options` usa a seleção quando não há `--component`. Menu de marcação: `choose_many` novo em `lib/common.sh` (números separados por espaço; Enter mantém). `status`, `doctor` e `update` mostram os não selecionados com a marca neutra. O padrão do PR é perguntado no install, depois da seleção, por `choose` e `ask`.

**Bloco do `CLAUDE.md` (`lib/claude/dev.sh`).** `claude_dev_block` monta as linhas pela seleção; como o `claude_dev_block_current` compara com o gerado, mudar a seleção deixa o componente `dev` desatualizado e o install regrava o bloco.

**`lib/doctor.sh`.** Seção do projeto quando há `dev.conf` com `GIT_PROVIDER`: reaproveita `pr_<provedor>_ready`.

**Plugin.** `claude-plugin/agents/reviewer.md` (nome `reviewer`, chamado como `dev:reviewer`): ferramentas `Read`, `Grep`, `Glob` e `Bash` só para `git diff`, `git log` e `git show`; recebe o caminho da spec e o base; devolve os achados com arquivo, linha, critério e gravidade, ou "sem achados". `skills/spec/SKILL.md`: frontmatter `allowed-tools`; menus de aprovação; branch sozinho; passos 8 (review) e 9 (PR); retomada pelos status `revisada` e `**PR**: <url>`; texto do cabeçalho deixa de dizer "sem subagentes". `plugin.json` sobe para 0.3.0. `commands/help.md` cita `dev pr`.

**Testes.** `tests/pr.bats` (novo) com `gh`, `az` e remotos falsos num repositório git temporário; `tests/claude.bats` para a seleção, o `az` e o bloco condicional; checagem do frontmatter da skill e do agente.

**Riscos.** (1) Reescrita do RTK: se o `allowed-tools` não casar com `rtk git ...`, a regra precisa cobrir as duas formas. (2) Flags do `az repos pr` conferidas no `az` 2.94.0 com a extensão `azure-devops` 1.0.12 (`create --draft --description`, `update --status completed --delete-source-branch --squash`, `list --source-branch --status`); falta confirmar o limite da descrição. (3) `gh` e `az` logados nesta máquina: o teste real fica possível. (4) `azure-cli` é grande; a confirmação do install avisa o tamanho.

## Checks
| Critério | Teste | Comando | Resultado |
|---|---|---|---|
| C1–C6 | seleção, migração, `--all`, `--component`, bloco condicional | `./tools/test.sh tests/claude.bats` | ✔ passou |
| C7–C9 | componente `az` com `az` e `apt-get` falsos | `./tools/test.sh tests/claude.bats` | ✔ passou (com `az` falso; a instalação pelo apt não é testada, pede sudo) |
| C10–C11 | padrão do PR no install | `./tools/test.sh tests/claude.bats` | ✔ passou |
| C12–C15 | `dev pr setup` com remotos github, azure e os dois | `./tools/test.sh tests/pr.bats` | ✔ passou |
| C16–C23 | `dev pr` em draft, ready e auto, PR existente, falhas | `./tools/test.sh tests/pr.bats` | ✔ passou (gh e az falsos; o PR de verdade não foi aberto) |
| C34 | setup azure marca o `az` instalado | `./tools/test.sh tests/pr.bats` | ✔ passou (o `az` ausente não é testável aqui: há um `/usr/bin/az` na máquina) |
| C24 | substituído pelo C42 | — | — |
| C35–C36 | `dev pr doctor` com tudo certo, chaves faltando, login, base ausente, chave SSH recusada com e sem senha | `./tools/test.sh tests/pr.bats` | ✔ passou (ssh falso, que só aceita com chave no agente; agente e `ssh-keygen` reais) |
| C37–C38 | `--fix` num terminal (setup, login, agente, `ssh-add` por askpass, nova conferência) e sem terminal | `./tools/test.sh tests/pr.bats` | ✔ passou (o `--fix` da ferramenta faltando chama o `dev claude install`, coberto em `tests/claude.bats`, não aqui) |
| C39 | agente de `~/.ssh/agent.sock` no `dev pr doctor` e no push do `dev pr` | `./tools/test.sh tests/pr.bats` | ✔ passou |
| C40–C41 | causa do push recusado e indicação do doctor | `./tools/test.sh tests/pr.bats` | ✔ passou |
| C43 | token revogado com a conta guardada: doctor e `dev pr` param antes do push | `./tools/test.sh tests/pr.bats` | ✔ passou (az falso; o token revogado de verdade, AADSTS50173, foi o caso do portal) |
| C44 | falha do `az repos pr create` com AADSTS | `./tools/test.sh tests/pr.bats` | ✔ passou |
| C42 | `dev doctor` sem pull requests | `./tools/test.sh tests/pr.bats` | ✔ passou |
| C25–C31 | frontmatter da skill e do agente, passos no texto | `./tools/test.sh tests/claude.bats` | ✔ passou (texto e frontmatter; o fluxo no Claude Code não foi rodado) |
| C32 | ajudas | `./tools/test.sh tests/commands.bats` | ✔ passou |
| C33 | documentação e mensagens do login | `grep -c "allow-no-subscriptions" USERGUIDE.html README.md lib/claude/az.sh lib/pr.sh` | ✔ 2, 1, 2, 1 |
| todos | portão completo | `./tools/check.sh` | ✘ (de novo depois do C42: 314 de 315) só o teste "plugin install do wordpress grava o atalho wp…" (`tests/plugins.bats`) não executa; já falhava no `main`, fora desta feature |
