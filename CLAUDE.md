# CLAUDE.md

Guia para manutenção e desenvolvimento deste repositório.

## Idioma

O repositório adota **português brasileiro na prosa e inglês nos nomes**. Essa divisão é um contrato rigoroso:

| Em inglês | Em português |
|---|---|
| Comandos, subcomandos e flags (`install`, `start`, `plugin install`) | Comentários no código |
| Nomes de arquivo e diretório (`lib/plugins.sh`, `plugins/laravel/`) | `README.md`, `USERGUIDE.html`, `CLAUDE.md` |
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
- `plugins/<app>/`: plugins de aplicação contendo `plugin.sh` (ferramentas e ciclo de vida), `recipe.sh` (scaffolding e hooks de projeto) e `agent.md` (notas em inglês da aplicação para a skill de agentes).
- `lib/agent.sh` e `lib/agent/skill.md`: `dev agent add` gera só a skill do Claude Code no projeto (`.claude/skills/dev/SKILL.md`); cada ferramenta entra por uma flag com o nome dela (`--playwright`, `--context7`, `--impeccable`, `--tlc`, `--all`). Os servidores MCP vão para o `.mcp.json`. O impeccable vem do instalador oficial na versão `IMPECCABLE_VERSION`, e o TLC do pacote `@tech-leads-club/skills-catalog` na versão `TLC_CATALOG_VERSION` (sha256 em `TLC_CATALOG_SHA256`, skill `TLC_VERSION`), todos em `versions.sh`; o `dev agent update` troca uma skill de outra versão pela fixada. O método spec-driven grava um bloco marcado no `CLAUDE.md` do projeto, que manda carregar a skill do dev uma vez por sessão, e os subagentes de `lib/agent/agents/` em `.claude/agents/` (`dev-scout`, `dev-planner`, `dev-worker`, `dev-worker-plus`, `dev-worker-deep`, `dev-verifier`, `dev-screens`, `dev-scribe`), cada um com o modelo e o esforço da fase no frontmatter. O `.claude/settings.json` recebe as permissões dos comandos do dev (`agent_settings_rules`: libera os que só leem e testam, nega os destrutivos e as chamadas diretas a `php`, `composer`, `mysql` e `wp`) e, com o TLC, `model` e `effortLevel` da sessão principal (Opus, esforço alto) quando o usuário não os definiu. A skill inclui só as ferramentas detectadas no projeto: os textos de cada uma ficam em `lib/agent/tools/` e os dos métodos em `lib/agent/methods/` (o do TLC traz os gates do `dev gate` e o subagente de cada fase, com a escalada de tier quando um gate falha duas vezes). O dev atende só o Claude Code. O conteúdo da skill é em inglês, lido pelo Claude Code. O `.gitignore` leva para o git o que é do time (`.mcp.json`, `.claude/`, `CLAUDE.md`, `.specs/`, `PRODUCT.md`, `DESIGN.md`, `.impeccable/`) e deixa de fora o pessoal (`.claude/settings.local.json`, `CLAUDE.local.md`, `.impeccable/config.local.json`, `.impeccable/hook.cache.json`) e o binário do impeccable, que cada máquina baixa: as receitas já o escrevem assim, e o `agent_gitignore` completa um `.gitignore` antigo. Num clone, o `dev agent update` instala nesta máquina o que o `.mcp.json` pede (`agent_machine_install`) e o `dev up` avisa o que falta (`agent_machine_hint`). Issues e pull requests ficam com o `gh`: os servidores do GitHub, do Figma e do Penpot saíram do dev, e o `dev agent update` (`agent_retire`) tira dos projetos antigos as entradas que o dev gravou e, da máquina, o `mcp-remote`, o bloco do `~/.bashrc` e as chaves `GITHUB_PAT` e `PENPOT_MCP_KEY`.
- `lib/test.sh`: `dev test` lista, prepara e roda as suítes que cada receita declara (`recipe_test_suites`, `recipe_test_ready`, `recipe_test_init`, `recipe_test_run`) e cria o usuário de teste temporário (`recipe_test_user_create`, `recipe_test_user_remove`), apagado no `dev down`.
- `lib/lint.sh` e `lib/gate.sh`: `dev lint` roda os linters que a receita reconhece no projeto (`recipe_lint_tools`, `recipe_lint`, `recipe_lint_prepare`, `recipe_lint_hint`), só nos `.php` alterados com `--changed` ou `--since <ref>`, e corrige com `--fix` (`LINT_FIX`); quando o projeto não traz o próprio phpcs, o dev fornece o moodle-cs ou o WPCS em `~/.dev/runtime/lint` (`lint_cs_install`, versões `PHPCS_VERSION`, `MOODLE_CS_VERSION` e `WPCS_VERSION` em `versions.sh`), instalado no primeiro uso; `dev gate task|phase|feature` é o portão de qualidade do método (tarefa: lint do que não entrou num commit e unitários; fase: lint do ramo e suíte unitária inteira; feature: isso e o e2e completo). A receita diz o tipo de cada suíte (`recipe_test_kind`: `unit` ou `e2e`) e como restringi-la ao alvo (`recipe_gate_args`, código 3 quando não há testes). A saída é uma linha por passo e o fim do relatório na falha; o relatório inteiro fica em `~/.dev/gate/<projeto>/`.
- `lib/browser.sh`: `dev browser` instala o Chrome for Testing com chromedriver (sha256 fixado em `versions.sh`) e o Playwright MCP; `dev browser mcp <projeto>` é o servidor MCP que o `dev agent add --playwright` configura (servidor `dev-playwright`), restrito a `https://<projeto>.localhost`, `https://test.<projeto>.localhost` e ao Mailpit.
- `lib/context7.sh`: `dev context7` instala o Context7 MCP (versão fixada em `versions.sh`); `dev context7 mcp` é o servidor que o `dev agent add --context7` configura (servidor `dev-context7`), com a chave só por variável de ambiente.
- `lib/keys.sh`: `dev agent key context7` grava em `~/.dev/config` a chave do Context7 (`CONTEXT7_API_KEY`), que o dev entrega ao servidor por variável de ambiente; `key_retire` apaga as chaves das ferramentas que saíram do dev. A receita informa a versão instalada da aplicação (`recipe_version`) e o `agent.md` lista os IDs do Context7.
- `lib/pin.sh`: `dev pin` grava no `dev.conf` a versão instalada da aplicação (`WORDPRESS_VERSION`, `MOODLE_VERSION` e, numa build semanal do Moodle, `MOODLE_COMMIT`), pelas funções `recipe_pin` e `recipe_pin_key` da receita; o `dev new` e o `dev up` gravam sozinhos quando falta. O `dev up` de um clone sem o núcleo baixa a versão fixada. O Laravel não tem chave: quem fixa é o `composer.lock`.
- Todo projeto responde também em `https://test.<projeto>.localhost`, o endereço das suítes que exigem um site separado (Behat).
- Estado em `~/.dev`, cache de download em `~/.cache/dev`.
