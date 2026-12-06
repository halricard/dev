# Push por HTTPS no dev pr quando o SSH recusa a chave
**Tamanho**: média · **Status**: concluída (2026-12-06, C1–C11) · aprovada (2026-12-06) - "Aprovar"

## Objetivo
O `dev pr` roda sem terminal (no Claude Code), onde uma chave SSH com senha fora do agente não tem como ser usada. Quando o SSH recusa a chave do remoto, o push passa a ir por HTTPS com o login que o `dev pr` já exige (`gh` no GitHub, `az` no Azure DevOps), sem mudar a configuração do git; o `dev pr doctor` passa a considerar pronto o projeto que só funciona por HTTPS.

## Critérios
- C1: QUANDO o remoto do PR for SSH e o SSH recusar a chave (sem chave, sem agente, chave fora do agente ou chave não cadastrada), O `dev pr` DEVE refazer o push por HTTPS no endereço do provedor (`https://github.com/<owner>/<repo>.git` ou `https://dev.azure.com/<org>/<projeto>/_git/<repo>`) e seguir até abrir o PR.
- C2: QUANDO cair para HTTPS, O `dev pr` DEVE mostrar uma linha dizendo que o push foi por HTTPS com o login do `gh` ou do `az`, e a dica da causa do SSH (a mesma do `pr_ssh_hint`).
- C3: O push por SSH DEVE rodar sem pedir senha nem usuário (`BatchMode=yes`, `GIT_TERMINAL_PROMPT=0`), para cair no HTTPS em vez de travar ou pedir a senha da chave.
- C4: No GitHub, a credencial do HTTPS DEVE vir do `gh` (`gh auth git-credential`), com os helpers do sistema cortados para `https://github.com`.
- C5: No Azure DevOps, a credencial DEVE ser o header `Authorization` só para `https://dev.azure.com/<org>/`: `Basic` com o `AZURE_DEVOPS_EXT_PAT`, quando existe; senão `bearer` com o token do `az account get-access-token --resource 499b84ac-…`.
- C6: O `dev pr` NÃO DEVE mudar o remoto, o `.git/config` nem o `~/.gitconfig`, e o token NÃO DEVE aparecer na linha de comando de nenhum processo nem em arquivo: a troca de URL e a credencial vão por variáveis `GIT_CONFIG_*` do próprio processo.
- C7: SE o push por HTTPS também falhar, ENTÃO O `dev pr` DEVE parar antes de abrir o PR, com a causa do git no HTTPS, a dica do SSH e o `dev pr doctor --fix`.
- C8: ENQUANTO o modo `auto` estiver usando HTTPS, a remoção do branch remoto e o fetch do base DEVEM usar o mesmo HTTPS, com a credencial renovada depois da espera do CI (o token do Entra dura cerca de uma hora).
- C9: QUANDO o `dev pr doctor` vir o SSH recusado e o HTTPS responder, O SISTEMA DEVE mostrar o acesso como ok "por HTTPS, com o login do <gh|az>", com a dica da causa do SSH, sem contar problema; com `--fix`, ele ainda tenta antes carregar a chave no agente (sem agente ou chave fora dele), como hoje.
- C10: SE o SSH for recusado e o HTTPS também falhar, ENTÃO O `dev pr doctor` DEVE apontar o problema de acesso com a causa do git no HTTPS e a dica do SSH; sem login no `gh`/`az`, não tenta o HTTPS.
- C11: A ajuda do `dev pr`, o `README.md`, o `USERGUIDE.html` e o `CLAUDE.md` DEVEM descrever o HTTPS de reserva.

## Fora do escopo
- Remoto que já é HTTPS: segue como hoje, com a credencial que o git do usuário tiver.
- GitHub Enterprise e Azure DevOps Server (só `github.com` e `dev.azure.com`/`visualstudio.com`, como o resto do `dev pr`).
- Trocar o remoto para HTTPS ou rodar `gh auth setup-git` de forma permanente.

## Suposições e decisões
| Item | Escolha | Motivo | Origem |
|---|---|---|---|
| Gatilho do HTTPS | Qualquer recusa da chave SSH (`nokey`, `noagent`, `unloaded`, `unregistered`) | O login do gh/az já foi conferido antes do push e basta | usuário |
| Doctor | Pronto por HTTPS, com a dica do SSH; `--fix` ainda carrega a chave | O doctor diz pronto quando o `dev pr` funciona | usuário |
| Alcance | Só durante o `dev pr`, por variáveis de ambiente do processo | Não mexer na configuração do git do usuário | usuário |
| Detecção | Tentar o push por SSH com `BatchMode=yes` e cair no HTTPS na recusa, sem uma consulta prévia | Uma ida à rede a menos no caminho feliz; num terminal, deixa de pedir a senha da chave e usa o HTTPS | suposição |
| Mecanismo da URL | `url.<https>.insteadOf=<url ssh do remoto>` | Vale para push, fetch e delete, mantém o nome do remoto e o upstream (`-u`) | suposição |
| Credencial do GitHub | Helper `!gh auth git-credential`, como o `gh auth setup-git` grava, mas só no ambiente | Mecanismo oficial do gh; o token não passa pelo dev | suposição |
| Mecanismo conferido | Com o git 2.43 real: `remote get-url --push` e `ls-remote --get-url` dão a URL HTTPS; o `extraheader` casa com `dev.azure.com/<org>/` e não com outro host | Os testes trocam a URL pelo repositório local | verificação |
| Credencial do Azure | `http.<org>.extraheader`, como a documentação do Azure DevOps mostra | Mecanismo oficial; o az não tem helper de credencial do git | suposição |

## Checks
| Critério | Teste | Comando | Resultado |
|---|---|---|---|
| C1, C2, C4, C6 | tests/pr.bats: SSH recusado no GitHub, push por HTTPS com o helper do gh | `./tools/test.sh tests/pr.bats` | passou (39/39 no pr.bats) |
| C1, C2, C5, C6 | tests/pr.bats: SSH recusado no Azure, push por HTTPS com bearer; com PAT, Basic | `./tools/test.sh tests/pr.bats` | passou (39/39 no pr.bats) |
| C3 | tests/pr.bats: o ssh do push recebe `BatchMode=yes` | `./tools/test.sh tests/pr.bats` | passou (39/39 no pr.bats) |
| C7 | tests/pr.bats: HTTPS também recusado para antes do PR, com as causas | `./tools/test.sh tests/pr.bats` | passou (39/39 no pr.bats) |
| C8 | tests/pr.bats: auto por HTTPS apaga o branch e atualiza o base | `./tools/test.sh tests/pr.bats` | passou (39/39 no pr.bats) |
| C9, C10 | tests/pr.bats: doctor pronto por HTTPS; doctor com HTTPS recusado | `./tools/test.sh tests/pr.bats` | passou (39/39 no pr.bats) |
| C11 | grep nas docs e na ajuda | `grep -n HTTPS README.md USERGUIDE.html CLAUDE.md lib/pr.sh` | passou (README 3, USERGUIDE 2, CLAUDE 1, ajuda e lib/pr.sh 20) |
| todos | portão completo | `./tools/check.sh` | sintaxe, pipelines, shellcheck e identificadores limpos; bats 321 de 322: o teste "plugin install do wordpress grava o atalho wp…" (tests/plugins.bats) não executa, igual no main, fora desta feature |

Sem `dev.conf` na raiz deste repositório: o review pelo subagente e o `dev pr` exigem um projeto do dev e não rodaram.
