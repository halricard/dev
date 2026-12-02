# Atualizar a versão fixada de um componente do dev claude
**Tamanho**: grande · **Status**: rascunho

## Objetivo
Trocar a versão fixada de uma ferramenta de IA com um comando só (`dev claude update --component <id> --version <x.y.z|latest>`), que grava o `versions.sh`, aplica a atualização e diz no fim o que mudou. Mostrar com `dev claude outdated` quais versões fixadas estão atrás da última publicada.

## Critérios
- C1: QUANDO o usuário rodar `dev claude update --component <id> --version <v>`, com `<id>` entre `impeccable`, `rtk`, `caveman` e `playwright`, O SISTEMA DEVE gravar `<v>` na variável do componente no `versions.sh` (e, no `rtk`, o sha256 de cada arquitetura) e aplicar a atualização desse componente com a versão nova.
- C2: QUANDO `<v>` for `latest`, O SISTEMA DEVE resolver a última versão estável publicada na origem do componente (npm `latest` ou a última release do GitHub) e seguir como em C1.
- C3: QUANDO a atualização terminar com sucesso, O SISTEMA DEVE mostrar a versão anterior e a nova, o diff do `versions.sh`, o comando git para commitar e o aviso para reiniciar o Claude Code, sem fazer commit.
- C4: SE a versão pedida não existir na origem, ENTÃO O SISTEMA DEVE parar com erro antes de mudar o `versions.sh` ou a instalação.
- C5: SE a instalação da versão nova falhar, ENTÃO O SISTEMA DEVE devolver ao `versions.sh` as linhas anteriores e terminar com erro.
- C6: SE `--version` vier sem `--component`, com um componente sem versão fixada (`dev`, `context7`, `gh`) ou com uma versão exata (não `latest`) para mais de um componente, ENTÃO O SISTEMA DEVE parar com erro dizendo quais componentes aceitam `--version`.
- C12: QUANDO o usuário rodar `dev claude update --component all --version latest` (ou uma lista, como `--component rtk,impeccable --version latest`), O SISTEMA DEVE aplicar C1 e C2 a cada componente com versão fixada que o dev instalou, pular os outros com um aviso, e, se um falhar, voltar só as linhas dele no `versions.sh`, seguir com os demais e terminar com erro e o resumo de cada um.
- C7: QUANDO `--version` vier com `--plan`, O SISTEMA DEVE mostrar a versão atual, a nova e o que seria atualizado, sem mudar o `versions.sh` nem a instalação.
- C8: QUANDO `<v>` for igual à versão fixada, O SISTEMA DEVE manter o `versions.sh` sem mudança e seguir como o `update` normal.
- C9: QUANDO o usuário rodar `dev claude outdated`, O SISTEMA DEVE listar, para Impeccable, RTK, Caveman, Playwright MCP e skills CLI, a versão fixada e a última publicada, marcar as atrasadas e, para cada uma que tenha componente, mostrar o comando `dev claude update --component <id> --version <última>`.
- C10: SE uma origem não responder no `outdated`, ENTÃO O SISTEMA DEVE marcar a linha como sem resposta e seguir com as outras.
- C11: QUANDO o usuário pedir a ajuda (`dev claude help`), O SISTEMA DEVE mostrar `--version` no `update` e o comando `outdated`.

## Fora do escopo
- Versões do resto do `versions.sh` (MySQL, Node, Composer, Mailpit, Chrome, WP-CLI, linters, runtimes PHP).
- Commit automático.
- Override de versão só na máquina (fora do `versions.sh`).
- `--version` para o skills CLI: o `outdated` o mostra, mas a troca é à mão no `versions.sh`.
- Avisar de versão nova no `status` e no `doctor`: os dois continuam sem rede.

## Suposições e decisões
| Item | Escolha | Motivo | Origem |
|---|---|---|---|
| Onde grava a versão | No `versions.sh` do repositório do dev | É o fluxo natural de subir uma versão: o time recebe a mesma | usuário |
| Commit | Não commita; mostra o diff e o comando git | O git fica com o usuário | usuário |
| Abrangência do `outdated` | Só as ferramentas de IA | São as que o `--version` atualiza | usuário |
| Nome | `dev claude outdated` | `status` e `doctor` seguem rápidos e sem rede | usuário |
| Origem de cada versão | impeccable e playwright: npm (`dist-tags.latest`); rtk e caveman: última release do GitHub (sem pré-release); skills CLI: npm | É de onde o dev já instala cada um | suposição |
| Sha256 do rtk | Lido do `checksums.txt` da release, para x86_64 e aarch64 | O dev confere o binário pelo sha256 fixado | suposição |
| Prefixo `v` | Aceita com ou sem; grava no formato atual de cada variável (`CAVEMAN_VERSION` com `v`, as outras sem) | Evita erro bobo de digitação | suposição |
| Versão menor que a fixada | Aceita, com aviso de downgrade | Serve para voltar de uma versão com problema | suposição |
| Código de saída do `outdated` | 0, mesmo com atrasadas ou origem sem resposta | É um relatório, não um gate | suposição |
| `--component all --version latest` | Aceito; `all` vale os componentes com versão fixada que o dev instalou; versão exata só com um componente | Pedido do usuário; versão exata não faz sentido para ferramentas diferentes | usuário |
| Componente com versão fixada mas não instalado pelo dev, no `all` | Pula, sem mudar o pin | Não troca o contrato do time por uma versão que esta máquina não testou | suposição |
| `all` e o skills CLI | Fica de fora, como no `--version` | Não é um componente; o `outdated` o mostra | suposição |
| Repositório do dev sem git | Atualiza normalmente e pula o diff | O dev pode vir de um tarball | suposição |

## Design
- `lib/claude_versions.sh` (novo), carregado pelo `lib/claude.sh`:
  - `claude_version_var <id>`: nome da variável fixada (`IMPECCABLE_VERSION`, `RTK_VERSION`, `CAVEMAN_VERSION`, `PLAYWRIGHT_MCP_VERSION`); vazio nos componentes sem versão.
  - `claude_version_latest <id|skills>`: consulta a origem (curl no `registry.npmjs.org/<pacote>` ou no `api.github.com/repos/<repo>/releases/latest`, com `jq`) e imprime a versão.
  - `claude_version_exists <id> <v>`: confere a versão na origem (npm `/<pacote>/<v>`, GitHub `/releases/tags/<tag>`).
  - `claude_version_pin <var> <valor>`: troca a linha `VAR="..."` do `versions.sh` mantendo o comentário, e o valor no processo atual; guarda as linhas anteriores para o rollback (C5).
  - `claude_rtk_checksums <v>`: lê o `checksums.txt` da release e devolve os sha256 de x86_64 e aarch64.
  - `claude_outdated`: monta a tabela de C9 e C10.
- `lib/claude.sh`:
  - `claude_options` aceita `--version <v>` e `--version=<v>`.
  - `claude_update` valida C6, resolve e confere a versão (C2, C4), mostra o plano (C7), grava (C1), atualiza, faz o rollback na falha (C5) e fecha com o resumo (C3).
  - `cmd_claude` ganha `outdated`; `claude_usage` e `claude_help`, as linhas novas (C11).
- Testes em `tests/claude.bats`, com um `curl` falso que responde ao npm e ao GitHub por fixtures e uma cópia do `versions.sh` no `DEV_ROOT` do teste.
- Documentação: README (seção do `dev claude`), `claude-plugin/commands/help.md` e a linha do `lib/claude.sh` no `CLAUDE.md`.
- Riscos:
  - API do GitHub sem token: 60 requisições por hora por IP. O `outdated` faz 2 e o `--version` faz 1 ou 2.
  - O `versions.sh` é carregado na partida: depois de gravá-lo, a variável precisa mudar também no processo, senão o update instala a versão antiga.
  - O formato da linha (`VAR="x"   # comentário`) tem que ser preservado: o `tools/check.sh` e o time leem o arquivo.

## Checks
| Critério | Teste | Comando | Resultado |
|---|---|---|---|
| C1 | update --version grava o versions.sh e instala a versão (impeccable; rtk com sha256) | `./tools/test.sh tests/claude.bats` | |
| C2 | --version latest resolve pela origem falsa | `./tools/test.sh tests/claude.bats` | |
| C3 | saída mostra antes/depois, diff, git e reiniciar; nenhum commit | `./tools/test.sh tests/claude.bats` | |
| C4 | versão inexistente não muda nada | `./tools/test.sh tests/claude.bats` | |
| C5 | instalador falso falha e o versions.sh volta | `./tools/test.sh tests/claude.bats` | |
| C6 | --version sem componente, com dois e com gh dá erro | `./tools/test.sh tests/claude.bats` | |
| C7 | --plan --version não muda nada | `./tools/test.sh tests/claude.bats` | |
| C8 | mesma versão não altera o versions.sh | `./tools/test.sh tests/claude.bats` | |
| C9 | outdated lista fixada, última e o comando | `./tools/test.sh tests/claude.bats` | |
| C10 | origem fora do ar vira "sem resposta" | `./tools/test.sh tests/claude.bats` | |
| C11 | help mostra --version e outdated | `./tools/test.sh tests/claude.bats` | |
| C12 | all latest atualiza os instalados, pula os outros e faz rollback só do que falha | `./tools/test.sh tests/claude.bats` | |
| todos | portão completo | `./tools/check.sh` | |
