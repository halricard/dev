#!/usr/bin/env bats
# Testes do dev agent: skill do dev e ferramentas opcionais para o Claude Code.

load helper

# Instalações simuladas: os testes só conferem os arquivos gravados no projeto.
install_stubs='
  install_browser() { :; }
  browser_install_deps() { :; }
  install_playwright_mcp() { :; }
  install_context7_mcp() { :; }
  agent_install_tlc() { mkdir -p "$1/.claude/skills/tlc-spec-driven" && printf -- "---\nname: tlc-spec-driven\nmetadata:\n  version: %s\n---\ntlc\n" "$TLC_VERSION" > "$1/.claude/skills/tlc-spec-driven/SKILL.md"; }
  agent_install_impeccable() { mkdir -p "$1/.claude/skills/impeccable" && printf -- "---\nname: impeccable\nversion: %s\n---\nui\n" "$IMPECCABLE_VERSION" > "$1/.claude/skills/impeccable/SKILL.md"; }
'

agent() { in_project 'source "$DEV_ROOT/lib/agent.sh"; '"$install_stubs"' '"$1"; }

skill() { printf '%s\n' "$TEST_PROJECT/.claude/skills/dev/SKILL.md"; }

# ------------------------------------------------------------------ skill dev
@test "agent add gera a skill com os dados do projeto" {
  project_conf APP=wordpress DATABASE=test_site
  run agent 'cmd_agent add'
  [ "$status" -eq 0 ]
  local file; file="$(skill)"
  [ -f "$file" ]
  grep -q '^name: dev$' "$file"
  grep -q 'generated-by: dev agent' "$file"
  grep -q 'test-site' "$file"
  grep -q 'test_site' "$file"
  grep -q 'https://test-site.localhost' "$file"
  grep -q 'dev exec wp' "$file"
  ! grep -q '{{' "$file"
}

@test "agent add sem flags grava só a skill, sem ferramentas nem método" {
  project_conf APP=laravel DATABASE=test_site
  run agent 'cmd_agent add'
  [ "$status" -eq 0 ]
  grep -q 'php artisan' "$(skill)"
  ! grep -q '## Feature work' "$(skill)"
  [ ! -e "$TEST_PROJECT/.mcp.json" ]
  [ ! -e "$TEST_PROJECT/CLAUDE.md" ]
  [ "$(ls "$TEST_PROJECT/.claude/skills")" = "dev" ]
}

@test "agent add moodle inclui as notas e a UI do Moodle" {
  project_conf APP=moodle DATABASE=test_site
  run agent 'cmd_agent add'
  [ "$status" -eq 0 ]
  grep -q 'purge_caches' "$(skill)"
  grep -q '### Moodle UI' "$(skill)"
}

@test "agent add não grava credenciais do banco" {
  project_conf APP=wordpress DATABASE=test_site
  run agent 'config_set MYSQL_PASSWORD "segredo-unico-123"; cmd_agent add --all'
  [ "$status" -eq 0 ]
  ! grep -rq 'segredo-unico-123' "$TEST_PROJECT"
}

@test "agent add rejeita flag desconhecida e as antigas com o uso" {
  project_conf APP=wordpress
  local flag
  for flag in codex --browser --docs; do
    run agent "cmd_agent add $flag"
    [ "$status" -ne 0 ]
    [[ "$output" == *"opção desconhecida: $flag"* ]]
    [[ "$output" == *"--playwright"* ]]
  done
  [ ! -d "$TEST_PROJECT/.claude" ]
}

@test "agent remove não aceita alvo" {
  project_conf APP=wordpress
  run agent 'cmd_agent add; cmd_agent remove claude'
  [ "$status" -ne 0 ]
  [[ "$output" == *"uso:"* ]]
  [ -f "$(skill)" ]
}

@test "agent add preserva arquivo que o dev não gerou" {
  project_conf APP=wordpress
  mkdir -p "$TEST_PROJECT/.claude/skills/dev"
  echo "minha skill" > "$(skill)"
  run agent 'cmd_agent add'
  [ "$status" -eq 0 ]
  [[ "$output" == *"mantido"* ]]
  [ "$(cat "$(skill)")" = "minha skill" ]
}

@test "agent add é idempotente" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress
  run agent 'cmd_agent add --all'
  local before mcp claude
  before="$(cat "$(skill)")"; mcp="$(cat "$TEST_PROJECT/.mcp.json")"; claude="$(cat "$TEST_PROJECT/CLAUDE.md")"
  run agent 'cmd_agent add --all'
  [ "$status" -eq 0 ]
  [ "$(cat "$(skill)")" = "$before" ]
  [ "$(cat "$TEST_PROJECT/.mcp.json")" = "$mcp" ]
  [ "$(cat "$TEST_PROJECT/CLAUDE.md")" = "$claude" ]
}

@test "agent update regenera a skill instalada" {
  project_conf APP=wordpress DATABASE=old_db
  run agent 'cmd_agent add'
  project_conf APP=wordpress DATABASE=new_db
  run agent 'cmd_agent update'
  [ "$status" -eq 0 ]
  grep -q 'new_db' "$(skill)"
}

@test "agent update sem skill instalada não cria nada" {
  project_conf APP=wordpress
  run agent 'cmd_agent update'
  [ "$status" -eq 0 ]
  [[ "$output" == *"nenhuma skill do dev instalada"* ]]
  [ ! -e "$TEST_PROJECT/.claude" ]
}

@test "agent remove apaga só o gerado e limpa diretórios vazios" {
  project_conf APP=wordpress
  run agent 'cmd_agent add'
  mkdir -p "$TEST_PROJECT/.claude/skills/outra"
  run agent 'cmd_agent remove'
  [ "$status" -eq 0 ]
  [ ! -e "$TEST_PROJECT/.claude/skills/dev" ]
  [ -d "$TEST_PROJECT/.claude/skills/outra" ]

  rmdir "$TEST_PROJECT/.claude/skills/outra"
  run agent 'cmd_agent add; cmd_agent remove'
  [ ! -e "$TEST_PROJECT/.claude" ]
}

@test "agent list mostra a skill e cada ferramenta" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress
  run agent 'cmd_agent list'
  [ "$status" -eq 0 ]
  [[ "$output" == *"skill dev"*"disponível"* ]]
  run agent 'cmd_agent add --context7; cmd_agent list'
  [[ "$output" == *"skill dev"*"instalado"* ]]
  [[ "$output" == *"Context7"*".mcp.json  dev-context7"*"instalado"* ]]
  [[ "$output" == *"Playwright"*"disponível"* ]]
  [[ "$output" == *"TLC Spec-Driven"*"disponível"* ]]
  [[ "$output" != *"GitHub"* && "$output" != *"Figma"* && "$output" != *"Penpot"* ]]
}

@test "agent fora de um projeto falha" {
  run libraries 'source "$DEV_ROOT/lib/agent.sh"; cd "$BATS_TEST_TMPDIR" && cmd_agent add'
  [ "$status" -ne 0 ]
}

@test "dev help lista os comandos e as flags de agent" {
  run dev_cmd help
  [[ "$output" == *"agent add"* ]]
  local flag
  for flag in --playwright --context7 --impeccable --tlc --all; do
    [[ "$output" == *"$flag"* ]]
  done
  for flag in --figma --penpot --github; do
    [[ "$output" != *"$flag"* ]]
  done
}

@test "dev new não aceita mais --agent" {
  run dev_cmd new wordpress meu-site --agent
  [ "$status" -ne 0 ]
  [[ "$output" == *"opção desconhecida: --agent"* ]]
}

# --------------------------------------------------------- servidores MCP
@test "agent add --playwright grava o servidor sem segredo nem caminho da máquina" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress DATABASE=test_site
  run agent 'config_set MYSQL_PASSWORD "segredo-unico-123"; cmd_agent add --playwright'
  [ "$status" -eq 0 ]
  local file="$TEST_PROJECT/.mcp.json"
  grep -q '"dev-playwright"' "$file"
  grep -q '"browser"' "$file"
  grep -q '"test-site"' "$file"
  ! grep -q 'segredo-unico-123' "$file"
  ! grep -q "$HOME" "$file"
  grep -q '### Browser: Playwright (`dev-playwright`)' "$(skill)"
  ! grep -q '### Documentation: Context7' "$(skill)"
}

@test "agent add --playwright preserva outros servidores e o remove tira só o do dev" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress
  printf '{"mcpServers":{"outro":{"command":"x"}},"extra":1}\n' > "$TEST_PROJECT/.mcp.json"
  run agent 'cmd_agent add --playwright'
  [ "$status" -eq 0 ]
  grep -q '"outro"' "$TEST_PROJECT/.mcp.json"
  grep -q '"dev-playwright"' "$TEST_PROJECT/.mcp.json"
  run agent 'cmd_agent remove'
  [ "$status" -eq 0 ]
  grep -q '"outro"' "$TEST_PROJECT/.mcp.json"
  grep -q '"extra"' "$TEST_PROJECT/.mcp.json"
  ! grep -q '"dev-playwright"' "$TEST_PROJECT/.mcp.json"
}

@test "agent add não mexe em .mcp.json inválido nem em servidor alheio" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress
  printf '{ quebrado' > "$TEST_PROJECT/.mcp.json"
  run agent 'cmd_agent add --playwright'
  [ "$status" -eq 0 ]
  [[ "$output" == *"não é JSON válido"* ]]
  [ "$(cat "$TEST_PROJECT/.mcp.json")" = "{ quebrado" ]

  printf '{"mcpServers":{"dev-context7":{"type":"http","url":"https://outro.example/mcp"}}}\n' > "$TEST_PROJECT/.mcp.json"
  run agent 'cmd_agent add --context7'
  [[ "$output" == *"não é do dev"* ]]
  grep -q 'outro.example' "$TEST_PROJECT/.mcp.json"
  run agent 'cmd_agent remove'
  grep -q 'outro.example' "$TEST_PROJECT/.mcp.json"
}

@test "agent add --context7 grava o servidor sem a chave de API" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=laravel DATABASE=test_site
  run agent 'config_set CONTEXT7_API_KEY "ctx7sk-chave-unica-123"; cmd_agent add --context7'
  [ "$status" -eq 0 ]
  local file="$TEST_PROJECT/.mcp.json"
  grep -q '"dev-context7"' "$file"
  grep -q '"context7",' "$file"
  ! grep -q '"docs"' "$file"
  ! grep -rq 'ctx7sk-chave-unica-123' "$TEST_PROJECT"
  ! grep -q "$HOME" "$file"
  grep -q '### Documentation: Context7 (`dev-context7`)' "$(skill)"
}

@test "agent update migra os servidores no formato antigo" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress
  run agent 'cmd_agent add'
  printf '{"mcpServers":{"dev-browser":{"command":"dev","args":["browser","mcp","test-site"]},"dev-docs":{"command":"dev","args":["docs","mcp"]},"outro":{"command":"x"}}}\n' \
    > "$TEST_PROJECT/.mcp.json"
  run agent 'cmd_agent update'
  [ "$status" -eq 0 ]
  local file="$TEST_PROJECT/.mcp.json"
  grep -q '"dev-playwright"' "$file"
  grep -q '"dev-context7"' "$file"
  ! grep -q '"dev-browser"' "$file"
  ! grep -q '"dev-docs"' "$file"
  ! grep -q '"docs"' "$file"
  grep -q '"outro"' "$file"
  grep -q 'dev-playwright' "$(skill)"
}

@test "agent add recusa as ferramentas que saíram do dev" {
  project_conf APP=wordpress
  local flag
  for flag in --github --figma --penpot; do
    run agent "cmd_agent add $flag"
    [ "$status" -ne 0 ]
    [[ "$output" == *"não configura mais"*"gh"* ]]
  done
  [ ! -d "$TEST_PROJECT/.claude" ]
}

@test "agent update tira os servidores do GitHub, do Figma e do Penpot que o dev gravou" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress
  run agent 'cmd_agent add --context7'
  printf '%s\n' '{"mcpServers":{"dev-context7":{"command":"dev","args":["context7","mcp"]},' \
    '"github":{"command":"dev","args":["agent","mcp","github"]},' \
    '"figma":{"type":"http","url":"https://mcp.figma.com/mcp"},' \
    '"penpot":{"type":"http","url":"${PENPOT_URL:-https://design.penpot.app}/mcp/stream?userToken=${PENPOT_MCP_KEY:-}"},' \
    '"outro":{"command":"x"}}}' > "$TEST_PROJECT/.mcp.json"
  run agent 'load_project; agent_machine_ready() { return 0; }; agent_machine_hint'
  [[ "$output" == *"servidores que o dev não usa mais: github, figma, penpot"* ]]
  run agent 'cmd_agent update'
  [ "$status" -eq 0 ]
  [[ "$output" == *"removidos: github figma penpot"* ]]
  [[ "$output" == *"gh auth login"* ]]
  local file="$TEST_PROJECT/.mcp.json"
  ! grep -q '"github"\|"figma"\|"penpot"' "$file"
  grep -q '"dev-context7"' "$file"
  grep -q '"outro"' "$file"
}

@test "agent update mantém um servidor github que o dev não gravou" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress
  run agent 'cmd_agent add'
  printf '{"mcpServers":{"github":{"command":"docker","args":["run","github-mcp"]}}}\n' > "$TEST_PROJECT/.mcp.json"
  run agent 'cmd_agent update'
  [ "$status" -eq 0 ]
  grep -q '"github"' "$TEST_PROJECT/.mcp.json"
  [[ "$output" != *"não usa mais"* ]]
}

@test "agent update apaga desta máquina as chaves, o bloco do ~/.bashrc e o mcp-remote" {
  project_conf APP=wordpress
  printf '# meu bashrc\n# >>> dev agent key >>>\nexport PENPOT_MCP_KEY=x\n# <<< dev agent key <<<\nalias ll="ls -l"\n' > "$HOME/.bashrc"
  mkdir -p "$DEV_HOME/runtime/mcp-remote/0.16.6" "$DEV_HOME/mcp-remote"
  run agent 'cmd_agent add; config_set GITHUB_PAT ghp-velho; config_set PENPOT_MCP_KEY pp-velha; config_set CONTEXT7_API_KEY ctx7sk-fica; cmd_agent update'
  [ "$status" -eq 0 ]
  [[ "$output" == *"apagadas: GITHUB_PAT PENPOT_MCP_KEY"* ]]
  [[ "$output" == *"revogue o token no GitHub"* ]]
  [[ "$output" == *"bloco do dev agent key removido"* ]]
  [[ "$output" == *"mcp-remote removido"* ]]
  ! grep -q 'GITHUB_PAT\|PENPOT_MCP_KEY' "$DEV_HOME/config"
  grep -q 'CONTEXT7_API_KEY' "$DEV_HOME/config"
  [ "$(cat "$HOME/.bashrc")" = "$(printf '# meu bashrc\nalias ll="ls -l"')" ]
  [ ! -e "$DEV_HOME/runtime/mcp-remote" ]
  [ ! -e "$DEV_HOME/mcp-remote" ]

  # Um terminal aberto antes ainda exporta a chave: não há o que apagar.
  run agent 'export PENPOT_MCP_KEY=do-terminal-antigo; cmd_agent update'
  [ "$status" -eq 0 ]
  [[ "$output" != *"apagadas"* ]]
}

@test "um .mcp.json antigo que chama dev agent mcp github recebe o aviso fora da saída padrão" {
  run bash -c '"$1" agent mcp github 2>/dev/null' _ "$ROOT/dev"
  [ "$status" -ne 0 ]
  [ -z "$output" ]
  run bash -c '"$1" agent mcp github 2>&1 >/dev/null' _ "$ROOT/dev"
  [[ "$output" == *"dev agent update"* ]]
}

# ------------------------------------------------- impeccable, TLC e --all
@test "agent add --impeccable usa o instalador oficial e liga as regras de UI" {
  project_conf APP=moodle
  run agent 'cmd_agent add --impeccable'
  [ "$status" -eq 0 ]
  [[ "$output" == *"instalando o impeccable $IMPECCABLE_VERSION (instalador oficial, versão fixada pelo dev)"* ]]
  [ -f "$TEST_PROJECT/.claude/skills/impeccable/SKILL.md" ]
  grep -q '### UI direction: impeccable' "$(skill)"
  [[ "$output" == *"/impeccable init"* ]]
  [ ! -e "$TEST_PROJECT/CLAUDE.md" ]
}

@test "agent update troca o impeccable de outra versão pela fixada, com os subagentes" {
  project_conf APP=moodle
  mkdir -p "$TEST_PROJECT/.claude/skills/impeccable/scripts/bin" "$TEST_PROJECT/.claude/agents"
  printf -- '---\nname: impeccable\nversion: "4.9.0"\n---\nvelho\n' > "$TEST_PROJECT/.claude/skills/impeccable/SKILL.md"
  echo velho > "$TEST_PROJECT/.claude/agents/impeccable-retirado.md"
  echo meu > "$TEST_PROJECT/.claude/agents/meu-agente.md"
  run agent 'cmd_agent add'
  run agent '
    agent_install_impeccable() {
      mkdir -p "$1/.claude/skills/impeccable" "$1/.claude/agents"
      printf -- "---\nversion: %s\n---\nnovo\n" "$IMPECCABLE_VERSION" > "$1/.claude/skills/impeccable/SKILL.md"
      echo novo > "$1/.claude/agents/impeccable-documenter.md"
    }
    cmd_agent update'
  [ "$status" -eq 0 ]
  [[ "$output" == *"atualizando o impeccable de 4.9.0 para $IMPECCABLE_VERSION"* ]]
  grep -q novo "$TEST_PROJECT/.claude/skills/impeccable/SKILL.md"
  [ ! -e "$TEST_PROJECT/.claude/skills/impeccable/scripts/bin" ]
  [ -f "$TEST_PROJECT/.claude/agents/impeccable-documenter.md" ]
  [ ! -e "$TEST_PROJECT/.claude/agents/impeccable-retirado.md" ]
  [ -f "$TEST_PROJECT/.claude/agents/meu-agente.md" ]

  # Na versão fixada, o update não reinstala.
  run agent 'agent_install_impeccable() { echo "não devia rodar"; return 1; }; cmd_agent update'
  [ "$status" -eq 0 ]
  [[ "$output" != *"impeccable de"* ]]
  [[ "$output" != *"não devia rodar"* ]]
}

@test "o aviso do dev up aponta o impeccable fora da versão fixada" {
  project_conf APP=moodle
  run agent 'cmd_agent add --playwright'
  mkdir -p "$TEST_PROJECT/.claude/skills/impeccable"
  printf -- '---\nversion: 4.9.0\n---\n' > "$TEST_PROJECT/.claude/skills/impeccable/SKILL.md"
  run agent 'load_project; agent_machine_ready() { return 0; }; agent_machine_hint'
  [ "$status" -eq 0 ]
  [[ "$output" == *"impeccable do projeto está na versão 4.9.0; o dev fixa a $IMPECCABLE_VERSION"* ]]
  [[ "$output" == *"dev agent update"* ]]
}

@test "agent add avisa quando o instalador oficial não deixa a skill no lugar" {
  project_conf APP=wordpress
  run agent 'agent_install_tlc() { :; }; cmd_agent add --tlc'
  [ "$status" -eq 0 ]
  [[ "$output" == *"não gerou a skill tlc-spec-driven"* ]]
  [ ! -e "$TEST_PROJECT/CLAUDE.md" ]
}

@test "os instaladores oficiais rodam fora do projeto e só a skill vem para ele" {
  project_conf APP=wordpress
  # O projeto fica dentro de outro repositório, como um ~/Code versionado.
  mkdir -p "$BATS_TEST_TMPDIR/.git"
  run agent '
    agent_install_impeccable() {
      [[ "$1" != "$PROJECT_DIR" && -d "$1/.git" ]] || return 1
      mkdir -p "$1/.claude/skills/impeccable/scripts" "$1/.claude/agents" "$1/.agents" "$1/.cursor"
      echo ui > "$1/.claude/skills/impeccable/SKILL.md"
      echo sub > "$1/.claude/agents/impeccable-documenter.md"
      echo x > "$1/.claude/skills/impeccable/scripts/impeccable"
      echo "{}" > "$1/.claude/settings.local.json"
      echo "{}" > "$1/.agents/.skill-lock.json"
    }
    cmd_agent add --impeccable'
  [ "$status" -eq 0 ]
  [ -f "$TEST_PROJECT/.claude/skills/impeccable/SKILL.md" ]
  [ -f "$TEST_PROJECT/.claude/skills/impeccable/scripts/impeccable" ]
  [ -f "$TEST_PROJECT/.claude/agents/impeccable-documenter.md" ]
  [ ! -e "$TEST_PROJECT/.claude/settings.local.json" ]
  [ ! -e "$TEST_PROJECT/.agents" ]
  [ ! -e "$TEST_PROJECT/.cursor" ]
  [ ! -e "$BATS_TEST_TMPDIR/.claude" ]
  [ ! -e "$BATS_TEST_TMPDIR/.agents" ]
}

@test "agent add --tlc instala o método e grava o bloco no CLAUDE.md" {
  project_conf APP=wordpress
  run agent 'cmd_agent add --tlc'
  [ "$status" -eq 0 ]
  [ -f "$TEST_PROJECT/.claude/skills/tlc-spec-driven/SKILL.md" ]
  grep -q '### Spec-driven method: TLC' "$(skill)"
  grep -q '#### Gates' "$(skill)"
  grep -q '#### Models per phase' "$(skill)"
  grep -q 'suggest `/model opus` and `/effort high`' "$(skill)"
  grep -q '| `dev-worker-deep` | Opus, high |' "$(skill)"
  grep -q 'dev gate feature' "$(skill)"
  local claude="$TEST_PROJECT/CLAUDE.md"
  grep -qxF '<!-- >>> dev agent -->' "$claude"
  grep -q 'tlc-spec-driven' "$claude"
  grep -q 'Load the `dev` skill once per session' "$claude"
}

@test "o bloco do CLAUDE.md preserva o texto do usuário e o remove tira só o bloco" {
  project_conf APP=wordpress
  printf '# Meu projeto\n\nRegras minhas.\n' > "$TEST_PROJECT/CLAUDE.md"
  run agent 'cmd_agent add --tlc; cmd_agent update; cmd_agent add --tlc'
  [ "$status" -eq 0 ]
  local claude="$TEST_PROJECT/CLAUDE.md"
  grep -q 'Regras minhas.' "$claude"
  [ "$(grep -c '>>> dev agent' "$claude")" -eq 1 ]
  run agent 'cmd_agent remove'
  [ "$status" -eq 0 ]
  [ "$(cat "$claude")" = "$(printf '# Meu projeto\n\nRegras minhas.')" ]
  [[ "$output" == *"continua em .claude/skills/tlc-spec-driven"* ]]
  [ -d "$TEST_PROJECT/.claude/skills/tlc-spec-driven" ]
}

@test "o CLAUDE.md criado só para o bloco some no remove" {
  project_conf APP=wordpress
  run agent 'cmd_agent add --tlc; cmd_agent remove'
  [ "$status" -eq 0 ]
  [ ! -e "$TEST_PROJECT/CLAUDE.md" ]
}

@test "agent update tira o bloco quando o método sai do projeto" {
  project_conf APP=wordpress
  run agent 'cmd_agent add --tlc'
  rm -rf "$TEST_PROJECT/.claude/skills/tlc-spec-driven"
  run agent 'cmd_agent update'
  [ "$status" -eq 0 ]
  [ ! -e "$TEST_PROJECT/CLAUDE.md" ]
  ! grep -q 'Spec-driven method' "$(skill)"
}

@test "agent add --all liga todas as ferramentas e o TLC" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=moodle
  run agent 'cmd_agent add --all'
  [ "$status" -eq 0 ]
  local file="$TEST_PROJECT/.mcp.json" name
  for name in dev-playwright dev-context7; do
    grep -q "\"$name\"" "$file"
  done
  [ -f "$TEST_PROJECT/.claude/skills/impeccable/SKILL.md" ]
  [ -f "$TEST_PROJECT/.claude/skills/tlc-spec-driven/SKILL.md" ]
  grep -q '>>> dev agent' "$TEST_PROJECT/CLAUDE.md"
  local section
  for section in 'Spec-driven method: TLC' 'Documentation: Context7' 'Browser: Playwright' \
                 'UI direction: impeccable'; do
    grep -q "### $section" "$(skill)"
  done
  ! grep -q '{{' "$(skill)"
  ! grep -qi 'figma\|penpot' "$(skill)"
  ! grep -q '"github"' "$file"
  run agent 'cmd_agent remove'
  [ ! -e "$file" ]
  [ ! -e "$TEST_PROJECT/CLAUDE.md" ]
}

@test "agent add termina com os passos que dependem do usuário" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress
  run agent 'unset CONTEXT7_API_KEY; cmd_agent add --all'
  [ "$status" -eq 0 ]
  [[ "$output" == *"PARA TERMINAR A CONFIGURAÇÃO"* ]]
  [[ "$output" == *"Context7 (opcional)"*"dev agent key context7"* ]]
  [[ "$output" == *"impeccable: na primeira tela"* ]]
  [[ "$output" == *"Playwright: pronto"* ]]
}

@test "agent add sem ferramentas não mostra passos pendentes" {
  project_conf APP=wordpress
  run agent 'cmd_agent add'
  [ "$status" -eq 0 ]
  [[ "$output" != *"PARA TERMINAR A CONFIGURAÇÃO"* ]]
}

# ------------------------------------------------------- versão e notas
@test "a skill traz testes, usuário de teste e endereço de teste nas notas do Moodle" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=moodle DATABASE=test_site
  run agent 'cmd_agent add --playwright'
  local file; file="$(skill)"
  grep -q 'dev test user' "$file"
  grep -q 'dev test behat' "$file"
  grep -q 'https://test.test-site.localhost' "$file"
  grep -q 'Never use, read or reset the real administrator account' "$file"
  ! grep -q '{{' "$file"
}

@test "a skill traz a versão da aplicação e os IDs do Context7" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=laravel DATABASE=test_site
  local app="$TEST_PROJECT/vendor/laravel/framework/src/Illuminate/Foundation"
  mkdir -p "$app"
  printf "<?php\nclass Application {\n    const VERSION = '12.38.1';\n}\n" > "$app/Application.php"
  run agent 'cmd_agent add --context7'
  local file; file="$(skill)"
  grep -q 'Version: `12.38.1`' "$file"
  grep -q 'dev-context7' "$file"
  grep -q '/laravel/docs/<major>.x' "$file"
  ! grep -q '{{' "$file"
}

@test "a skill sem versão detectada pede para conferir no código" {
  project_conf APP=wordpress
  run agent 'cmd_agent add'
  local file; file="$(skill)"
  grep -q 'Version: not detected' "$file"
  grep -q '/websites/developer_wordpress_reference_hooks' "$file"
}

@test "as receitas leem a versão instalada sem rodar PHP" {
  mkdir -p "$TEST_PROJECT/wp/wp-includes" "$TEST_PROJECT/moodle/app"
  touch "$TEST_PROJECT/wp/wp-settings.php"
  printf "<?php\n\$wp_version = '6.8.3';\n" > "$TEST_PROJECT/wp/wp-includes/version.php"
  printf "<?php\n\$version  = 2025100600.00;\n\$release  = '5.1.1+ (Build: 20251212)';\n" > "$TEST_PROJECT/moodle/app/version.php"
  run libraries '
    load_recipe wordpress; recipe_version "'"$TEST_PROJECT/wp"'"
    load_recipe moodle; recipe_version "'"$TEST_PROJECT/moodle"'"
  '
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "6.8.3" ]
  [ "${lines[1]}" = "5.1.1+" ]
}

# ------------------------------------------------- .gitignore e outra máquina
dev_gitignore() { in_project 'load_recipe moodle; recipe_gitignore > .gitignore'; }

@test "agent add libera no .gitignore do dev os arquivos do time e deixa os pessoais de fora" {
  project_conf APP=wordpress
  printf '/*\n!/.gitignore\n!/dev.conf\n' > "$TEST_PROJECT/.gitignore"
  run agent 'cmd_agent add'
  [ "$status" -eq 0 ]
  [[ "$output" == *".gitignore  passa a versionar .mcp.json .claude/ CLAUDE.md .specs/ PRODUCT.md DESIGN.md .impeccable/"* ]]
  # O /* já ignora o CLAUDE.local.md; o settings.local.json voltaria com o .claude/.
  [[ "$output" == *"deixa de fora o que é pessoal: .claude/settings.local.json"* ]]
  ! grep -qxF '/CLAUDE.local.md' "$TEST_PROJECT/.gitignore"
  grep -qxF '!/.claude/' "$TEST_PROJECT/.gitignore"
  grep -qxF '/.claude/settings.local.json' "$TEST_PROJECT/.gitignore"
  grep -qxF '/.claude/skills/impeccable/scripts/bin/' "$TEST_PROJECT/.gitignore"
  grep -qxF '/.impeccable/config.local.json' "$TEST_PROJECT/.gitignore"
  grep -qxF '/.impeccable/hook.cache.json' "$TEST_PROJECT/.gitignore"
  [[ "$output" == *"deixa de fora o que cada máquina baixa: .claude/skills/impeccable/scripts/bin/"* ]]
  [ "$(grep -n '!/.claude/' "$TEST_PROJECT/.gitignore" | cut -d: -f1)" -lt \
    "$(grep -n '/.claude/settings.local.json' "$TEST_PROJECT/.gitignore" | cut -d: -f1)" ]

  local before; before="$(cat "$TEST_PROJECT/.gitignore")"
  run agent 'cmd_agent add'
  [ "$(cat "$TEST_PROJECT/.gitignore")" = "$before" ]
  [[ "$output" != *"passa a versionar"* ]]
}

@test "o git versiona o que o dev agent libera e ignora o que é pessoal" {
  command -v git >/dev/null || skip "sem git"
  project_conf APP=moodle
  dev_gitignore
  git -C "$TEST_PROJECT" init -q
  mkdir -p "$TEST_PROJECT/.claude/skills/dev" "$TEST_PROJECT/.specs" "$TEST_PROJECT/.impeccable"
  touch "$TEST_PROJECT/.mcp.json" "$TEST_PROJECT/CLAUDE.md" "$TEST_PROJECT/CLAUDE.local.md" \
        "$TEST_PROJECT/.claude/settings.local.json" "$TEST_PROJECT/.specs/spec.md" \
        "$TEST_PROJECT/PRODUCT.md" "$TEST_PROJECT/DESIGN.md" "$TEST_PROJECT/.impeccable/config.json" \
        "$TEST_PROJECT/.impeccable/config.local.json" "$TEST_PROJECT/.impeccable/hook.cache.json"
  run agent 'load_project; agent_gitignore'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  local path
  for path in .mcp.json CLAUDE.md .claude/skills/dev/SKILL.md .specs/spec.md PRODUCT.md DESIGN.md .impeccable/config.json; do
    ! git -C "$TEST_PROJECT" check-ignore -q "$path"
  done
  for path in .claude/settings.local.json CLAUDE.local.md data/x .claude/skills/impeccable/scripts/bin/linux-x64/impeccable \
              .impeccable/config.local.json .impeccable/hook.cache.json; do
    git -C "$TEST_PROJECT" check-ignore -q "$path"
  done
}

@test "agent add no git acrescenta ao .gitignore antigo e aponta o arquivo pessoal já versionado" {
  command -v git >/dev/null || skip "sem git"
  project_conf APP=moodle
  printf '/*\n!/.gitignore\n!/dev.conf\n' > "$TEST_PROJECT/.gitignore"
  git -C "$TEST_PROJECT" init -q
  mkdir -p "$TEST_PROJECT/.claude"
  echo '{}' > "$TEST_PROJECT/.claude/settings.local.json"
  git -C "$TEST_PROJECT" add -f .claude/settings.local.json
  run agent 'cmd_agent add'
  [ "$status" -eq 0 ]
  [[ "$output" == *".claude/settings.local.json não é do time, mas já está no git"* ]]
  [[ "$output" == *"git rm -r --cached .claude/settings.local.json"* ]]
  ! git -C "$TEST_PROJECT" check-ignore -q --no-index .mcp.json
  git -C "$TEST_PROJECT" check-ignore -q --no-index .claude/settings.local.json
}

@test "agent add num .gitignore que não ignora a raiz só acrescenta os pessoais" {
  project_conf APP=laravel
  printf '/vendor\n.env\n' > "$TEST_PROJECT/.gitignore"
  run agent 'cmd_agent add'
  [ "$status" -eq 0 ]
  ! grep -q '^!' "$TEST_PROJECT/.gitignore"
  grep -qxF '/.claude/settings.local.json' "$TEST_PROJECT/.gitignore"
  grep -qxF '/CLAUDE.local.md' "$TEST_PROJECT/.gitignore"
}

@test "agent add sem .gitignore não cria um" {
  project_conf APP=wordpress
  run agent 'cmd_agent add'
  [ "$status" -eq 0 ]
  [ ! -e "$TEST_PROJECT/.gitignore" ]
}

@test "agent update num clone instala nesta máquina o que o .mcp.json pede" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress
  run agent 'cmd_agent add --playwright --context7'
  run agent '
    agent_machine_ready() { return 1; }
    install_browser() { echo "instalou chrome"; }
    install_playwright_mcp() { echo "instalou playwright"; }
    install_context7_mcp() { echo "instalou context7"; }
    cmd_agent update'
  [ "$status" -eq 0 ]
  [[ "$output" == *"FERRAMENTAS DO CLAUDE CODE NESTA MÁQUINA"* ]]
  [[ "$output" == *"instalou chrome"*"instalou playwright"*"instalou context7"* ]]

  run agent 'agent_machine_ready() { return 0; }; cmd_agent update'
  [ "$status" -eq 0 ]
  [[ "$output" != *"NESTA MÁQUINA"* ]]
}

@test "o aviso do dev up lista o que falta nesta máquina e cala quando está tudo pronto" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress
  run agent 'cmd_agent add --playwright --context7'
  run agent '
    load_project
    agent_machine_ready() { [[ "$1" != playwright ]]; }
    agent_machine_hint'
  [ "$status" -eq 0 ]
  [[ "$output" == *"usa Playwright, que esta máquina"* ]]
  [[ "$output" == *"dev agent update"* ]]

  run agent '
    load_project
    agent_machine_ready() { return 0; }
    agent_machine_hint'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "o .gitignore do projeto ignora o arquivo pessoal mesmo que o git global já o ignore" {
  command -v git >/dev/null || skip "sem git"
  project_conf APP=moodle
  printf '/*\n!/.gitignore\n!/dev.conf\n' > "$TEST_PROJECT/.gitignore"
  mkdir -p "$HOME/.config/git"
  printf '**/.claude/settings.local.json\n' > "$HOME/.config/git/ignore"
  git -C "$TEST_PROJECT" init -q
  run agent 'cmd_agent add'
  [ "$status" -eq 0 ]
  grep -qxF '/.claude/settings.local.json' "$TEST_PROJECT/.gitignore"
}

# ------------------------------------------- subagentes e .claude/settings.json
@test "o TLC traz um subagente por fase, com o modelo e o esforço dela" {
  project_conf APP=laravel
  run agent 'cmd_agent add --tlc'
  [ "$status" -eq 0 ]
  local dir="$TEST_PROJECT/.claude/agents" name model effort
  while read -r name model effort; do
    [ -f "$dir/$name.md" ]
    grep -qx "name: $name" "$dir/$name.md"
    grep -qx "model: $model" "$dir/$name.md"
    grep -qx "effort: $effort" "$dir/$name.md"
    grep -q 'generated-by: dev agent' "$dir/$name.md"
    grep -q "\`$name\`" "$(skill)"
  done <<'AGENTS'
dev-scout sonnet medium
dev-planner sonnet high
dev-worker sonnet medium
dev-worker-plus sonnet high
dev-worker-deep opus high
dev-verifier opus high
dev-screens opus medium
dev-scribe sonnet medium
AGENTS
  grep -q 'Never run the e2e suites' "$dir/dev-worker.md"
  grep -q 'dev gate task' "$dir/dev-worker.md"
  grep -qx 'disallowedTools: Edit, NotebookEdit' "$dir/dev-verifier.md"
  [[ "$output" == *"subagentes  .claude/agents/"*"dev-worker-deep"* ]]
}

@test "sem o TLC não há subagentes, e o que o usuário escreveu fica" {
  project_conf APP=wordpress
  mkdir -p "$TEST_PROJECT/.claude/agents"
  echo meu > "$TEST_PROJECT/.claude/agents/dev-worker.md"
  run agent 'cmd_agent add'
  [ "$(ls "$TEST_PROJECT/.claude/agents")" = "dev-worker.md" ]
  run agent 'cmd_agent add --tlc'
  [[ "$output" == *"mantidos: dev-worker"* ]]
  [ "$(cat "$TEST_PROJECT/.claude/agents/dev-worker.md")" = "meu" ]
  [ -f "$TEST_PROJECT/.claude/agents/dev-worker-deep.md" ]
  rm -rf "$TEST_PROJECT/.claude/skills/tlc-spec-driven"
  run agent 'cmd_agent update'
  [ "$status" -eq 0 ]
  [ "$(ls "$TEST_PROJECT/.claude/agents")" = "dev-worker.md" ]
}

@test "o settings.json libera os comandos que só leem e testam e nega os destrutivos" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=moodle
  run agent 'cmd_agent add'
  [ "$status" -eq 0 ]
  local file="$TEST_PROJECT/.claude/settings.json" dev rule
  dev="$(node -e 'const a=require(process.argv[1]).permissions.allow[0]; console.log(a.slice(5, a.indexOf(" gate")))' "$file")"
  for rule in "$dev gate *" "$dev lint *" "$dev test *" "$dev logs *" "$dev snapshot *"; do
    node -e 'process.exit(require(process.argv[1]).permissions.allow.includes(process.argv[2]) ? 0 : 1)' "$file" "Bash($rule)"
  done
  for rule in "$dev destroy *" "$dev db import *" "$dev passwd *" "php *" "composer *" "mysql *" "wp *"; do
    node -e 'process.exit(require(process.argv[1]).permissions.deny.includes(process.argv[2]) ? 0 : 1)' "$file" "Bash($rule)"
  done
  ! grep -q "exec \*\|db query" "$file"
  ! grep -q '"model"' "$file"
  [[ "$output" == *".claude/settings.json  permissões dos comandos do dev"* ]]
}

@test "com o TLC a sessão principal fica no Opus com esforço alto, sem passar por cima do usuário" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=laravel
  mkdir -p "$TEST_PROJECT/.claude"
  printf '{"permissions":{"allow":["Bash(git status)"]},"env":{"X":"1"}}\n' > "$TEST_PROJECT/.claude/settings.json"
  run agent 'cmd_agent add --tlc'
  [ "$status" -eq 0 ]
  local file="$TEST_PROJECT/.claude/settings.json"
  grep -q '"model": "opus"' "$file"
  grep -q '"effortLevel": "high"' "$file"
  grep -q 'Bash(git status)' "$file"
  grep -q '"X": "1"' "$file"

  node -e 'const f=process.argv[1], d=require(f); d.model="sonnet"; require("fs").writeFileSync(f, JSON.stringify(d))' "$file"
  run agent 'cmd_agent update'
  grep -q '"model":"sonnet"\|"model": "sonnet"' "$file"

  run agent 'cmd_agent remove'
  [ "$status" -eq 0 ]
  grep -q 'Bash(git status)' "$file"
  grep -q '"X"' "$file"
  grep -q 'sonnet' "$file"
  ! grep -q 'effortLevel\|gate \*' "$file"
}

@test "o settings.json gerado só pelo dev some no remove" {
  command -v node >/dev/null || skip "sem node"
  project_conf APP=wordpress
  run agent 'cmd_agent add --tlc; cmd_agent remove'
  [ "$status" -eq 0 ]
  [ ! -e "$TEST_PROJECT/.claude/settings.json" ]
  [ ! -e "$TEST_PROJECT/.claude/agents" ]
}

@test "o TLC vem do catálogo fixado, conferido pelo sha256" {
  project_conf APP=wordpress
  local build="$BATS_TEST_TMPDIR/catalog" sha
  mkdir -p "$build/package/skills/(development)/tlc-spec-driven/scripts" "$build/package/skills/(design)/outra"
  printf -- '---\nname: tlc-spec-driven\nmetadata:\n  version: 9.9.9\n---\n' > "$build/package/skills/(development)/tlc-spec-driven/SKILL.md"
  echo x > "$build/package/skills/(development)/tlc-spec-driven/scripts/validate_tasks.py"
  mkdir -p "$DEV_CACHE"
  tar -czf "$DEV_CACHE/skills-catalog-0.0.1.tgz" -C "$build" package
  sha="$(sha256sum "$DEV_CACHE/skills-catalog-0.0.1.tgz" | cut -d' ' -f1)"
  run in_project 'source "$DEV_ROOT/lib/agent.sh"
    TLC_CATALOG_VERSION=0.0.1 TLC_CATALOG_SHA256='"$sha"' TLC_VERSION=9.9.9
    cmd_agent add --tlc'
  [ "$status" -eq 0 ]
  [[ "$output" == *"instalando o TLC Spec-Driven 9.9.9 (catálogo do Tech Leads Club 0.0.1, versão fixada pelo dev)"* ]]
  [ -f "$TEST_PROJECT/.claude/skills/tlc-spec-driven/scripts/validate_tasks.py" ]
  [ ! -e "$TEST_PROJECT/.claude/skills/outra" ]
  [ ! -e "$TEST_PROJECT/.catalog" ]

  # Outro sha256: o pacote do cache não serve e o download falha sem rede.
  printf '#!/bin/sh\nexit 7\n' > "$STUBS_BIN/curl"; chmod +x "$STUBS_BIN/curl"
  rm -rf "$TEST_PROJECT/.claude/skills/tlc-spec-driven"
  run in_project 'source "$DEV_ROOT/lib/agent.sh"
    TLC_CATALOG_VERSION=0.0.1 TLC_CATALOG_SHA256=0000 TLC_VERSION=9.9.9
    cmd_agent add --tlc'
  [[ "$output" == *"o instalador do TLC Spec-Driven falhou"* ]]
  [ ! -e "$TEST_PROJECT/.claude/skills/tlc-spec-driven" ]
}

@test "agent update troca o TLC de outra versão pela fixada" {
  project_conf APP=wordpress
  mkdir -p "$TEST_PROJECT/.claude/skills/tlc-spec-driven"
  printf -- '---\nname: tlc-spec-driven\nmetadata:\n  version: 4.0.0\n---\nvelho\n' > "$TEST_PROJECT/.claude/skills/tlc-spec-driven/SKILL.md"
  run agent 'cmd_agent add'
  run agent 'load_project; agent_machine_ready() { return 0; }; agent_machine_hint'
  [[ "$output" == *"TLC Spec-Driven do projeto está na versão 4.0.0; o dev fixa a $TLC_VERSION"* ]]
  run agent 'cmd_agent update'
  [ "$status" -eq 0 ]
  [[ "$output" == *"atualizando o TLC Spec-Driven de 4.0.0 para $TLC_VERSION"* ]]
  ! grep -q velho "$TEST_PROJECT/.claude/skills/tlc-spec-driven/SKILL.md"
}
