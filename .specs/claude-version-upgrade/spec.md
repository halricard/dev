# Subir a versão fixada das ferramentas do dev claude
**Tamanho**: grande · **Status**: concluída (2026-12-02) · aprovada (2026-12-02) - "prefiro a sua recomendação. pode implementar."

## Objetivo
`dev claude upgrade [<id>[@<versão>] ...]` troca a versão fixada de uma ferramenta de IA no `versions.sh`, aplica a troca e diz no fim o que mudou. `dev claude outdated` mostra quais versões fixadas estão atrás da última publicada. O `dev claude update` continua só aplicando o que está fixado.

## Critérios
- C1: QUANDO o usuário rodar `dev claude upgrade <id>@<v>`, com `<id>` entre `impeccable`, `rtk`, `caveman` e `playwright`, O SISTEMA DEVE gravar `<v>` na variável do componente no `versions.sh` (no `rtk`, também o sha256 de cada arquitetura) e instalar esse componente na versão nova.
- C2: QUANDO o componente vier sem `@<v>` (ou com `@latest`), O SISTEMA DEVE resolver a última versão estável publicada na origem (npm `latest` ou a última release do GitHub) e seguir como em C1.
- C3: QUANDO o `upgrade` vier sem componentes, O SISTEMA DEVE aplicar C2 a cada componente com versão fixada que o dev instalou nesta máquina, e pular, com um aviso, os que ele não instalou.
- C4: QUANDO o `upgrade` terminar, O SISTEMA DEVE mostrar, por componente, a versão anterior e a nova (ou que já estava na última), o diff do `versions.sh`, o comando git para commitar e o aviso para reiniciar o Claude Code, sem fazer commit.
- C5: SE uma versão pedida não existir na origem, ENTÃO O SISTEMA DEVE parar com erro antes de mudar o `versions.sh` ou a instalação.
- C6: SE a instalação de um componente falhar, ENTÃO O SISTEMA DEVE devolver ao `versions.sh` só as linhas desse componente, seguir com os demais e terminar com erro.
- C7: SE o componente for desconhecido ou não tiver versão fixada (`dev`, `context7`, `gh`), ENTÃO O SISTEMA DEVE parar com erro dizendo quais componentes aceitam `upgrade`.
- C8: QUANDO o `upgrade` vier com `--plan`, O SISTEMA DEVE mostrar a versão atual e a nova de cada componente, sem mudar o `versions.sh` nem a instalação.
- C9: QUANDO a versão resolvida for igual à fixada, O SISTEMA DEVE manter o `versions.sh` e não reinstalar o componente.
- C10: QUANDO o usuário rodar `dev claude outdated`, O SISTEMA DEVE listar, para Impeccable, RTK, Caveman, Playwright MCP e skills CLI, a versão fixada e a última publicada, marcar as atrasadas e mostrar o comando `dev claude upgrade <id>` de cada componente atrasado.
- C11: SE uma origem não responder no `outdated` ou no `upgrade` sem versão, ENTÃO O SISTEMA DEVE dizer que ela não respondeu; o `outdated` segue com as outras linhas e o `upgrade` não muda aquele componente.
- C12: QUANDO o usuário pedir a ajuda (`dev claude help`), O SISTEMA DEVE mostrar `upgrade` e `outdated` e a diferença entre `update` e `upgrade`.

## Fora do escopo
- Versões do resto do `versions.sh` (MySQL, Node, Composer, Mailpit, Chrome, WP-CLI, linters, runtimes PHP).
- Commit automático.
- Override de versão só na máquina (fora do `versions.sh`).
- `upgrade` do skills CLI: o `outdated` o mostra, mas a troca é à mão no `versions.sh`.
- Avisar de versão nova no `status` e no `doctor`: os dois continuam sem rede.
- Mudar o comportamento do `dev claude update`.

## Suposições e decisões
| Item | Escolha | Motivo | Origem |
|---|---|---|---|
| Onde grava a versão | No `versions.sh` do repositório do dev | É o fluxo natural de subir uma versão: o time recebe a mesma | usuário |
| Commit | Não commita; mostra o diff e o comando git | O git fica com o usuário | usuário |
| Abrangência do `outdated` | Só as ferramentas de IA | São as que o `upgrade` atualiza | usuário |
| Nome do relatório | `dev claude outdated` | `status` e `doctor` seguem rápidos e sem rede | usuário |
| Verbo e sintaxe | `upgrade [<id>[@<versão>] ...]`, separado do `update` | `update` aplica o fixado, `upgrade` troca o fixado; `nome@versão` dá uma versão por componente | usuário (aceitou a recomendação) |
| Origem de cada versão | impeccable, playwright e skills CLI: npm (`dist-tags.latest`); rtk e caveman: última release do GitHub (sem pré-release) | É de onde o dev já instala cada um | suposição |
| Sha256 do rtk | Lido do `checksums.txt` da release, para x86_64 e aarch64 | O dev confere o binário pelo sha256 fixado | suposição |
| Prefixo `v` | Aceita com ou sem; grava no formato de cada variável (`CAVEMAN_VERSION` com `v`, as outras sem) | Evita erro bobo de digitação | suposição |
| Versão menor que a fixada | Aceita, com aviso de downgrade | Serve para voltar de uma versão com problema | suposição |
| Componente nomeado que o dev não instalou | Grava a versão e instala, como o `install` faria | Pedido explícito; diferente do `upgrade` sem argumentos (C3) | suposição |
| Confirmação | Pergunta antes de mudar, como o `update`; `--yes` sem terminal | Mesmo contrato dos outros comandos que mudam a máquina | suposição |
| Código de saída do `outdated` | 0, mesmo com atrasadas ou origem sem resposta | É um relatório, não um gate | suposição |
| Repositório do dev sem git | Atualiza normalmente e pula o diff | O dev pode vir de um tarball | suposição |

## Design
- `lib/claude_versions.sh` (novo), carregado pelo `lib/claude.sh`:
  - `claude_version_var <id>`: a variável fixada (`IMPECCABLE_VERSION`, `RTK_VERSION`, `CAVEMAN_VERSION`, `PLAYWRIGHT_MCP_VERSION`, e `SKILLS_CLI_VERSION` para o `skills` do `outdated`); vazio nos componentes sem versão.
  - `claude_version_latest <id>`: consulta a origem (curl no `registry.npmjs.org/<pacote>/latest` ou no `api.github.com/repos/<repo>/releases/latest`, com `jq`) e imprime a versão sem `v`.
  - `claude_version_exists <id> <v>`: confere a versão na origem (npm `/<pacote>/<v>`, GitHub `/releases/tags/<tag>`).
  - `claude_version_pin <var> <valor>`: troca o valor de `VAR="..."` no `versions.sh`, mantendo alinhamento e comentário, e no processo atual.
  - `claude_rtk_checksums <v>`: lê o `checksums.txt` da release e devolve os sha256 de x86_64 e aarch64.
  - `claude_upgrade` e `claude_outdated`.
- `lib/claude.sh`: `cmd_claude` ganha `upgrade` e `outdated`; `claude_usage` e `claude_help`, as linhas novas (C12). O `upgrade` reaproveita `claude_lock`, `claude_confirm`, `claude_backup_create` e a função `claude_<id>_update` de cada componente.
- Rollback (C6): antes de gravar, guarda as linhas atuais das variáveis do componente; na falha, regrava essas linhas e as variáveis no processo.
- Testes em `tests/claude.bats`, com um `curl` falso que responde ao npm e ao GitHub por fixtures e uma cópia do `versions.sh` num `DEV_ROOT` do teste.
- Documentação: README (seção do `dev claude`), `claude-plugin/commands/help.md` e a linha do `lib/claude.sh` no `CLAUDE.md`.
- Riscos:
  - API do GitHub sem token: 60 requisições por hora por IP. O `outdated` faz 2; o `upgrade`, até 3 por componente do GitHub.
  - O `versions.sh` é carregado na partida: depois de gravá-lo, a variável precisa mudar também no processo, senão o componente instala a versão antiga.
  - O formato da linha (`VAR="x"   # comentário`) tem que ser preservado.

## Checks
| Critério | Teste | Comando | Resultado |
|---|---|---|---|
| C1 | upgrade impeccable@x grava e instala; rtk@x grava também os sha256 | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| C2 | upgrade impeccable resolve a última pela origem falsa | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| C3 | upgrade sem argumentos sobe os instalados e pula os outros | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| C4 | saída com antes/depois, diff, git e reiniciar; nenhum commit | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| C5 | versão inexistente não muda nada | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| C6 | instalador falso falha e só as linhas dele voltam | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| C7 | upgrade gh e upgrade foo dão erro | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| C8 | upgrade --plan não muda nada | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| C9 | mesma versão: versions.sh igual e nenhum instalador chamado | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| C10 | outdated lista fixada, última e o comando | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| C11 | origem fora do ar vira "sem resposta" | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| C12 | help mostra upgrade, outdated e a diferença do update | `./tools/test.sh tests/claude.bats` | passou (claude.bats 87/87) |
| todos | portão completo | `./tools/check.sh` | sintaxe, armadilhas, shellcheck e nomes ok; testes 266/267: o teste 5 do tests/plugins.bats (atalho wp) não executa, igual na main antes desta feature |
