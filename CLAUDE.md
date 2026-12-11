# CLAUDE.md

Guia para manutenção e desenvolvimento deste repositório.

## Idioma

O repositório adota **português brasileiro na prosa e inglês nos nomes**. Essa divisão é um contrato rigoroso:

| Em inglês | Em português |
|---|---|
| Comandos, subcomandos e flags (`install`, `start`, `plugin install`) | Comentários no código |
| Nomes de arquivo e diretório (`lib/plugins.sh`, `plugins/moodle/`) | `README.md`, `USERGUIDE.html`, `CLAUDE.md` |
| Nomes de função, variável e variável de ambiente (`start_mysql`, `DEV_HOME`) | Mensagens de saída (`ok`, `warn`, `bad`, `info`, `hint`, `step`, `die`) |
| Chaves e nomes de artefatos gerados (`dev.conf`, `dev.schedule`, `dev.workers`, pool `[dev]`, `dev.service`) | Telas de ajuda (`usage()`), dicas e mensagens de erro |

Funções novas devem se chamar, por exemplo, `load_project`, não `carregar_projeto`. Variáveis de configuração usam `DEFAULT_PHP`, não `PHP_PADRAO`.

## Verificação e Portão de Qualidade

O portão de entrada para qualquer alteração é o script `tools/check.sh`, que executa:
1. Validação de sintaxe (`bash -n`).
2. Detecção de variáveis locais auto-referenciadas.
3. Detecção de pipelines sem guarda sob `pipefail`.
4. Validação de ausência de crases na ajuda.
5. Permissões de bit de execução nos scripts.
6. Ausência de artefatos temporários no repositório.
7. Validação de identificadores proibidos (`tools/banned-identifiers.txt`).
8. Análise estática com `shellcheck`.
9. Bateria completa de testes automatizados com bats (`tools/test.sh`).

Para rodar as validações:
```bash
./tools/check.sh                     # Portão completo
./tools/test.sh                      # Apenas suíte de testes BATS
./tools/test.sh tests/commands.bats  # Teste de um arquivo específico
```

## Arquitetura

O comando principal se chama `dev`.
- `dev` é o despachante principal que carrega bibliotecas modulares em `lib/` e despacha subcomandos.
- `lib/common.sh`: base com caminhos `DEV_*`, utilitários de saída e leitura de `dev.conf`.
- `lib/plugins.sh`: gerenciador do catálogo e ciclo de vida de plugins em `plugins/`.
- `plugins/<app>/`: plugins de aplicação contendo `plugin.sh` (ferramentas e ciclo de vida) e `recipe.sh` (scaffolding e hooks de projeto).
- `runtimes/` e `tools/build-runtimes.sh`: PHP e nginx estáticos, pré-compilados e versionados no git, com sha256 em `runtimes/manifest.sh` e `runtimes/SHA256SUMS`. O dev fornece duas séries do PHP, cada uma na última correção de segurança: a 8.5 (padrão, `PHP_RUNTIME_VERSION` no manifesto) e a 8.4 (a mais alta que o Moodle aceita, `recipe_php`). Para subir uma correção, mude `resolve_php_version` (`tools/build-runtimes.sh`) e `runtime_version` (`lib/runtime.sh`), rode o build e commite o tarball novo e os hashes. A 8.6 exige o static-php-cli 3 (o script fixa o 2.8.5, em `SPC_VERSION`). O dev não gera configuração de agente de IA dentro dos projetos: a parte de IA é o `dev claude`, global por máquina.
- `lib/test.sh`: `dev test` lista, prepara e roda as suítes que cada receita declara (`recipe_test_suites`, `recipe_test_ready`, `recipe_test_init`, `recipe_test_run`) e cria o usuário de teste temporário (`recipe_test_user_create`, `recipe_test_user_remove`), apagado no `dev down`. `dev test --changed` (gate de uma tarefa) e `dev test --since <ref>` (fechamento) rodam o plano que a receita monta pelos arquivos alterados (`recipe_test_plan`, uma linha por execução com os argumentos do `dev test` separados por tab; `project_changed_files` em `lib/lint.sh`), uma linha de saída por execução, a inteira em `~/.dev/test/<projeto>/`, e pulam o resto depois de uma falha.
- `lib/lint.sh`: `dev lint` roda os linters que a receita reconhece no projeto (`recipe_lint_tools`, `recipe_lint`, `recipe_lint_prepare`, `recipe_lint_hint`), só nos `.php` alterados com `--changed` ou `--since <ref>`, e corrige com `--fix` (`LINT_FIX`); quando o projeto não traz o próprio phpcs, o dev fornece o moodle-cs ou o WPCS em `~/.dev/runtime/lint` (`lint_cs_install`, versões `PHPCS_VERSION`, `MOODLE_CS_VERSION` e `WPCS_VERSION` em `versions.sh`), instalado no primeiro uso. A saída é uma linha por linter e o fim da saída na falha; a saída inteira fica em `~/.dev/lint/<projeto>/`.
- `lib/pr.sh`: `dev pr setup` grava no `dev.conf` `GIT_PROVIDER` (`github` ou `azure`), `GIT_REMOTE`, `GIT_BASE` e `PR_MODE` (`draft`, `ready`, `auto`), detectando o provedor pelos remotos; a chave do projeto prevalece sobre a da máquina (`~/.dev/config`, perguntada no `dev claude install`). `dev pr` confere a ferramenta e o login, faz o push e abre o PR pelo `gh` (com o owner/repo do remoto) ou pelo `az repos pr` (organização, projeto e repositório tirados do remoto). O git do `dev pr` (push, fetch, remoção do branch e o `ls-remote` do doctor) vai sempre por HTTPS, com o login do `gh` (`gh auth git-credential`) ou do `az` (header `Authorization` com o token do Entra ou o `AZURE_DEVOPS_EXT_PAT`), só por `GIT_CONFIG_*` do processo (`pr_https_env`): o remoto SSH do usuário não muda, e uma chave com senha fora do agente não trava o PR. O `auto` espera o CI (`PR_WAIT`), faz merge commit, apaga o branch e avança o base local só por fast-forward; com o base aberto em outro worktree (`pr_base_worktree`), avança o base lá e fica no branch da feature; nunca usa `--admin` nem bypass de política. O `dev pr doctor` confere chaves, remoto, ferramenta, login e acesso ao remoto por HTTPS. Com `--fix` num terminal, roda o `dev pr setup`, o `dev claude install --component` e o login; sem terminal, só confere. Cada doctor fica no seu contexto: o `dev doctor` não confere pull requests.
- `lib/browser.sh`: `dev browser` instala o Chrome for Testing com chromedriver (sha256 fixado em `versions.sh`), o navegador da suíte Behat.
- `lib/pin.sh`: `dev pin` grava no `dev.conf` a versão instalada da aplicação (`WORDPRESS_VERSION`, `MOODLE_VERSION` e, numa build semanal do Moodle, `MOODLE_COMMIT`), pelas funções `recipe_pin` e `recipe_pin_key` da receita; o `dev new` e o `dev up` gravam sozinhos quando falta. O `dev up` de um clone sem o núcleo baixa a versão fixada.
- `lib/claude.sh`, `lib/claude_backup.sh`, `lib/claude_project.sh`, `lib/claude_versions.sh` e `lib/claude/<id>.sh`: `dev claude` instala, confere, atualiza e remove as ferramentas de IA na configuração global do Claude Code (`~/.claude`), cada uma pelo mecanismo oficial dela. Os componentes obrigatórios (`CLAUDE_REQUIRED`: `dev`, `playwright`, `gh`) e os opcionais (`CLAUDE_OPTIONAL`: `impeccable`, `rtk`, `caveman`, `context7`, `az`) são marcados num menu do install (`choose_many`) e gravados em `~/.dev/claude/selection`; sem o arquivo, valem os opcionais já instalados. O bloco do `CLAUDE.md` global só cita os selecionados. Cada componente responde a `claude_<id>_title`, `_check` (preenche `CHECK_STATE`, `CHECK_DETAIL`, `CHECK_HINT` sem mudar nada), `_plan`, `_install`, `_update` e `_remove`. O estado (o que o dev instalou, `preexisting=1` para binários que já existiam) fica em `~/.dev/claude/state`; os backups, em `~/.dev/claude/backups`. Antes de mudar o `~/.claude`, sempre backup; o reset só tira o que não é do dev e preserva login, sessões e histórico. O `dev claude init` (`lib/claude_project.sh`) prepara um projeto abrindo o Claude Code em cada passo que falta (`/init` e `/impeccable init`) e conferindo pelos arquivos que cada um grava; no projeto, ele só grava o bloco do `.gitignore` (`claude_gitignore_block`, entre `# >>> dev claude` e `# <<< dev claude`) com o que vai para o git e o que fica local. O `dev claude clean` tira de um projeto o que o antigo `dev agent` gerou, reconhecido pela marca `generated-by: dev agent`, pelos servidores do `.mcp.json` que chamam o `dev` e pelas regras exatas que ele gravava; o `--all` leva o projeto ao zero, tirando também `.specs/`, `.impeccable/`, `PRODUCT.md`, os blocos de IA do `.gitignore` e o que o Claude Code guarda do projeto (`~/.claude/projects/<pasta>`, a entrada no `~/.claude.json` e os prompts no `history.jsonl`). Versões fixadas em `versions.sh`: o `update` aplica o que está fixado; o `dev claude outdated` compara com a última publicada e o `dev claude upgrade <id>[@versão]` troca a versão fixada (`lib/claude_versions.sh`, `CLAUDE_PINNED` com a variável e a origem de cada uma), instala, devolve as linhas se a instalação falha e nunca commita. O plugin do dev fica em `claude-plugin/` (comandos `status`, `doctor`, `help`; skills `dev-environment` e `spec`, o spec-driven enxuto baseado no TLC, com crédito, que num projeto com `dev.conf` segue até o PR; agente `reviewer`, o revisor de sessão limpa que a `spec` chama antes do `dev pr`, com o checklist da aplicação em `skills/spec/review/<app>.md` no Moodle e no WordPress), servido pelo `.claude-plugin/marketplace.json` da raiz; o componente `dev` mantém também um bloco entre `<!-- >>> dev claude -->` e `<!-- <<< dev claude -->` no `~/.claude/CLAUDE.md` global (`claude_dev_block`), sem tocar no resto do arquivo. Os testes usam um `claude` falso (`tests/claude.bats`); para conferir de verdade sem tocar no `~/.claude`, rode com `HOME` e `DEV_HOME` apontando para um diretório temporário.
- Todo projeto responde também em `https://test.<projeto>.localhost`, o endereço das suítes que exigem um site separado (Behat).
- Estado em `~/.dev`, cache de download em `~/.cache/dev`.
