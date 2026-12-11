#!/usr/bin/env bats
# Testes do dev claude: componentes de IA na configuração global do Claude Code,
# backup, reset e restauração. O claude, o rtk, o gh, o npx e o npm são falsos:
# nada sai para a rede e o ~/.claude é o do sandbox do teste.

load helper

bats_require_minimum_version 1.5.0

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  export DEV_HOME="$BATS_TEST_TMPDIR/sandbox"
  export DEV_CACHE="$BATS_TEST_TMPDIR/cache"
  export NO_COLOR=1
  unset DEV_YES CLAUDE_CONFIG_DIR FAKE_NPX_FAIL FAKE_GH_AUTH FAKE_AZ_AUTH AZURE_DEVOPS_EXT_PAT
  export CALLS="$BATS_TEST_TMPDIR/calls"
  export FAKE_CLAUDE="$BATS_TEST_TMPDIR/fake-claude"
  export FAKE_CAVEMAN_VERSION="${CAVEMAN_VERSION#v}"
  FAKE_DEV_PLUGIN_VERSION="$(jq -r .version "$ROOT/claude-plugin/.claude-plugin/plugin.json")"
  export FAKE_DEV_PLUGIN_VERSION
  TEST_PROJECT="$BATS_TEST_TMPDIR/project"
  mkdir -p "$HOME/.claude" "$DEV_HOME" "$TEST_PROJECT" "$FAKE_CLAUDE"
  STUBS_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBS_BIN"
  # Só os falsos e o sistema: nenhum rtk, gh ou claude de verdade da máquina.
  export PATH="$STUBS_BIN:/usr/bin:/bin"
  fake_claude
  fake_rtk
  fake_gh
  fake_az
  fake_node
  fake_browser
  printf '#!/bin/sh\nexit 1\n' > "$STUBS_BIN/pgrep"; chmod +x "$STUBS_BIN/pgrep"
}

fake_claude() {
  cat > "$STUBS_BIN/claude" <<'SH'
#!/usr/bin/env bash
printf 'claude %s\n' "$*" >> "$CALLS"
state="$FAKE_CLAUDE"
[[ -f "$state/plugins.json" ]] || echo '[]' > "$state/plugins.json"
[[ -f "$state/markets.json" ]] || echo '[]' > "$state/markets.json"
cj="$HOME/.claude.json"
edit() { local f="$1"; shift; jq "$@" "$f" > "$f.tmp" && mv "$f.tmp" "$f"; }
case "$1" in
  --version) echo "2.1.333 (Claude Code)"; exit 0 ;;
  /init) [[ -n "${FAKE_INIT_FAIL:-}" ]] || echo "# Projeto" > CLAUDE.md; exit 0 ;;
  /setup-matt-pocock-skills)
    printf '\n## Agent skills\n' >> CLAUDE.md; mkdir -p docs/agents; echo github > docs/agents/issue-tracker.md; exit 0 ;;
  "/impeccable init") echo "# Produto" > PRODUCT.md; exit 0 ;;
  plugin)
    case "$2" in
      list) cat "$state/plugins.json" ;;
      install)
        version="0.1.0"
        [[ "$3" == caveman@caveman ]] && version="${FAKE_CAVEMAN_VERSION:-0.1.0}"
        [[ "$3" == dev@dev ]] && version="${FAKE_DEV_PLUGIN_VERSION:-0.1.0}"
        edit "$state/plugins.json" --arg id "$3" --arg v "$version" \
          '. + [{id: $id, version: $v, scope: "user", enabled: true, installPath: ""}]' ;;
      uninstall) edit "$state/plugins.json" --arg id "$3" 'map(select(.id != $id))' ;;
      update) ;;
      marketplace)
        case "$3" in
          list) cat "$state/markets.json" ;;
          add)
            source="${4%%#*}"; ref=""
            [[ "$4" == *"#"* ]] && ref="${4#*#}"
            if [[ -f "$source/.claude-plugin/marketplace.json" ]]; then
              name="$(jq -r .name "$source/.claude-plugin/marketplace.json")"
            else
              name="${source##*/}"
            fi
            edit "$state/markets.json" --arg n "$name" --arg r "$ref" '. + [{name: $n, ref: $r}]' ;;
          remove) edit "$state/markets.json" --arg n "$4" 'map(select(.name != $n))' ;;
          update) ;;
        esac ;;
    esac ;;
  mcp)
    case "$2" in
      add)
        shift 2
        while [[ "$1" == --* && "$1" != -- ]]; do shift 2; done
        name="$1"; shift
        [[ "$1" == -- ]] && shift
        command="$1"; shift
        [[ -f "$cj" ]] || echo '{}' > "$cj"
        list="$(printf '%s\n' "$@" | jq -R . | jq -sc .)"
        edit "$cj" --arg n "$name" --arg c "$command" --argjson a "$list" \
          '.mcpServers[$n] = {type: "stdio", command: $c, args: $a}' ;;
      remove)
        [[ -f "$cj" ]] && edit "$cj" --arg n "$3" 'del(.mcpServers[$n])' ;;
    esac ;;
esac
exit 0
SH
  chmod +x "$STUBS_BIN/claude"
}

# rtk falso que imita o rtk init -g: hook no settings.json, RTK.md e @RTK.md.
fake_rtk() {
  cat > "$STUBS_BIN/rtk" <<'SH'
#!/usr/bin/env bash
printf 'rtk %s\n' "$*" >> "$CALLS"
settings="$HOME/.claude/settings.json"
case "$1" in
  --version) echo "rtk ${FAKE_RTK_VERSION:-1.3.0}" ;;
  gain) echo "saved" ;;
  init)
    if [[ " $* " == *" --show "* ]]; then
      grep -q 'rtk hook claude' "$settings" 2>/dev/null && echo "[ok] Hook: rtk hook claude"
      exit 0
    fi
    if [[ " $* " == *" --uninstall "* ]]; then
      jq '.hooks.PreToolUse |= map(select(.hooks[0].command != "rtk hook claude"))' "$settings" > "$settings.tmp" \
        && mv "$settings.tmp" "$settings"
      rm -f "$HOME/.claude/RTK.md"
      sed -i '/^@RTK.md$/d' "$HOME/.claude/CLAUDE.md" 2>/dev/null
      exit 0
    fi
    [[ -f "$settings" ]] || echo '{}' > "$settings"
    if ! grep -q 'rtk hook claude' "$settings"; then
      jq '.hooks.PreToolUse += [{matcher: "Bash", hooks: [{type: "command", command: "rtk hook claude"}]}]' \
        "$settings" > "$settings.tmp" && mv "$settings.tmp" "$settings"
    fi
    echo "rtk" > "$HOME/.claude/RTK.md"
    grep -qx '@RTK.md' "$HOME/.claude/CLAUDE.md" 2>/dev/null || echo '@RTK.md' >> "$HOME/.claude/CLAUDE.md" ;;
esac
SH
  chmod +x "$STUBS_BIN/rtk"
}

fake_gh() {
  cat > "$STUBS_BIN/gh" <<'SH'
#!/usr/bin/env bash
case "$1" in
  --version) echo "gh version 2.46.0 (2026-01-01)" ;;
  auth) exit "${FAKE_GH_AUTH:-1}" ;;
esac
SH
  chmod +x "$STUBS_BIN/gh"
}

# az falso: a extensão azure-devops é um arquivo; o login vem de FAKE_AZ_AUTH.
fake_az() {
  export FAKE_AZ="$BATS_TEST_TMPDIR/fake-az"
  mkdir -p "$FAKE_AZ"
  cat > "$STUBS_BIN/az" <<'SH'
#!/usr/bin/env bash
printf 'az %s\n' "$*" >> "$CALLS"
case "$1 $2" in
  "version --query") echo "2.94.0" ;;
  "extension show") [[ -f "$FAKE_AZ/ext" ]] && echo "1.0.12" || exit 1 ;;
  "extension add") touch "$FAKE_AZ/ext" ;;
  "extension update") ;;
  "extension remove") rm -f "$FAKE_AZ/ext" ;;
  "account get-access-token") exit "${FAKE_AZ_AUTH:-1}" ;;
esac
SH
  chmod +x "$STUBS_BIN/az"
}

# Node do dev falso, com npx e npm que imitam os instaladores.
fake_node() {
  local bin="$DEV_HOME/runtime/node/$NODE_VERSION/bin"
  mkdir -p "$bin"
  printf 'DEFAULT_NODE=%s\n' "$NODE_VERSION" > "$DEV_HOME/config"
  cat > "$bin/node" <<'SH'
#!/usr/bin/env bash
printf 'node %s\n' "$*" >> "$CALLS"
SH
  cat > "$bin/npx" <<'SH'
#!/usr/bin/env bash
printf 'npx %s\n' "$*" >> "$CALLS"
args=" $* "
[[ -n "${FAKE_NPX_FAIL:-}" && "$args" == *"$FAKE_NPX_FAIL"* ]] && { echo "falha simulada" >&2; exit 1; }
case "$args" in
  *" impeccable@"*" install "*)
    version="${args#* impeccable@}"; version="${version%% *}"
    mkdir -p "$HOME/.claude/skills/impeccable" "$HOME/.claude/agents"
    printf -- '---\nname: impeccable\nversion: %s\n---\n' "$version" > "$HOME/.claude/skills/impeccable/SKILL.md"
    touch "$HOME/.claude/agents/impeccable-documenter.md" ;;
  *" skills@"*" add "*)
    collect=0
    for arg in "$@"; do
      if [[ "$arg" == --skill ]]; then collect=1; continue; fi
      [[ "$arg" == -* ]] && collect=0
      if (( collect )); then
        mkdir -p "$HOME/.claude/skills/$arg"
        printf -- '---\nname: %s\n---\n' "$arg" > "$HOME/.claude/skills/$arg/SKILL.md"
      fi
    done ;;
esac
SH
  cat > "$bin/npm" <<'SH'
#!/usr/bin/env bash
printf 'npm %s\n' "$*" >> "$CALLS"
prefix=""
while [[ $# -gt 0 ]]; do [[ "$1" == --prefix ]] && prefix="$2"; shift; done
mkdir -p "$prefix/node_modules/@playwright/mcp"
touch "$prefix/node_modules/@playwright/mcp/cli.js"
SH
  chmod +x "$bin/node" "$bin/npx" "$bin/npm"
}

fake_browser() {
  local prefix="$DEV_HOME/runtime/chrome/$CHROME_VERSION"
  mkdir -p "$prefix/chrome-linux64" "$prefix/chromedriver-linux64"
  printf '#!/bin/sh\n' > "$prefix/chrome-linux64/chrome"
  printf '#!/bin/sh\n' > "$prefix/chromedriver-linux64/chromedriver"
  chmod +x "$prefix/chrome-linux64/chrome" "$prefix/chromedriver-linux64/chromedriver"
}

# O lock em ~/.dev/claude é só um marcador de operação em andamento.
snapshot() {
  find "$HOME" "$DEV_HOME" \( -type d -printf '%p/\n' \) -o -printf '%p %s %T@\n' 2>/dev/null \
    | grep -v -e "^$DEV_HOME/claude/$" -e "^$DEV_HOME/claude/lock " | sort
}

calls_count() { grep -c -- "$1" "$CALLS" 2>/dev/null || true; }

hook_count() {
  jq '[.hooks // {} | .[] | .[] | .hooks[] | select(.command == "rtk hook claude")] | length' \
    "$HOME/.claude/settings.json"
}

# Configuração de outras instalações, mais login, histórico e projetos.
foreign_config() {
  mkdir -p "$HOME/.claude/skills/old-skill" "$HOME/.claude/skills/synced" \
           "$HOME/.claude/commands" "$HOME/.claude/agents" "$HOME/.claude/hooks" \
           "$HOME/.claude/projects/p1"
  echo x > "$HOME/.claude/skills/old-skill/SKILL.md"
  echo x > "$HOME/.claude/skills/synced/keep"
  echo x > "$HOME/.claude/commands/old.md"
  echo x > "$HOME/.claude/agents/old-agent.md"
  echo x > "$HOME/.claude/hooks/old-hook.sh"
  echo '{"token":"t"}' > "$HOME/.claude/.credentials.json"
  echo '{"h":1}' > "$HOME/.claude/history.jsonl"
  echo x > "$HOME/.claude/projects/p1/session.jsonl"
  printf 'Regra antiga\n' > "$HOME/.claude/CLAUDE.md"
  cat > "$HOME/.claude/settings.json" <<'JSON'
{"theme":"dark","model":"opus",
 "hooks":{"Stop":[{"hooks":[{"type":"command","command":"echo foreign"}]}]},
 "statusLine":{"type":"command","command":"~/.claude/statusline.sh"},
 "extraKnownMarketplaces":{"other":{"source":{"source":"github","repo":"x/other"}}}}
JSON
  echo '{"oauthAccount":{"x":1},"mcpServers":{"old":{"type":"stdio","command":"old-mcp","args":[]}}}' \
    > "$HOME/.claude.json"
  echo '[{"id":"thing@other","version":"1","scope":"user","enabled":true},{"id":"x@builtin","version":"unknown","scope":"user","enabled":true}]' \
    > "$FAKE_CLAUDE/plugins.json"
  echo '[{"name":"other"},{"name":"claude-plugins-official"}]' > "$FAKE_CLAUDE/markets.json"
}

# ------------------------------------------------------------------- comandos

@test "dev claude sem subcomando mostra o estado; subcomando desconhecido erra" {
  run dev_cmd claude
  [ "$status" -eq 0 ]
  [[ "$output" == *"CLAUDE CODE"* ]]
  [[ "$output" == *"impeccable"* ]]
  run dev_cmd claude voar
  [ "$status" -ne 0 ]
  [[ "$output" == *"uso:"* ]]
}

@test "a ajuda do dev lista o dev claude" {
  run dev_cmd help
  [[ "$output" == *"claude install"* ]]
  [[ "$output" == *"claude reset"* ]]
}

@test "componente desconhecido é recusado" {
  run dev_cmd claude install --component foo --plan
  [ "$status" -ne 0 ]
  [[ "$output" == *"componente desconhecido: foo"* ]]
}

@test "sem o Claude Code, o install para e aponta a instalação oficial" {
  rm "$STUBS_BIN/claude"
  run dev_cmd claude install --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"o Claude Code não está instalado"* ]]
  [[ "$output" == *"docs.anthropic.com"* ]]
}

# ------------------------------------------------------------------- install

@test "install --plan mostra o plano e não muda nada" {
  foreign_config
  local before
  before="$(snapshot)"
  run dev_cmd claude install --plan
  [ "$status" -eq 0 ]
  [[ "$output" == *"PLANO"* ]]
  [[ "$output" == *"apenas simulação"* ]]
  [[ "$output" == *"skill old-skill"* ]]
  [ "$(snapshot)" == "$before" ]
  [ "$(calls_count 'plugin install')" -eq 0 ]
  [ "$(calls_count 'mcp add')" -eq 0 ]
}

@test "install sem terminal e sem --yes não muda nada" {
  local before
  before="$(snapshot)"
  run dev_cmd claude install
  [ "$status" -ne 0 ]
  [[ "$output" == *"repita com --yes"* ]]
  [ "$(snapshot)" == "$before" ]
}

@test "install --yes instala os componentes e registra o que é do dev" {
  run dev_cmd claude install --yes --no-reset --all
  [ "$status" -eq 0 ]
  [[ "$output" == *"RESULTADO"* ]]
  [[ "$output" == *"backup"* ]]
  grep -q 'plugin install dev@dev' "$CALLS"
  grep -q 'plugin install context7@claude-plugins-official' "$CALLS"
  grep -q "plugin marketplace add $ROOT" "$CALLS"
  [ "$(jq -r '.mcpServers.playwright.command' "$HOME/.claude.json")" == "$ROOT/dev" ]
  [ "$(jq -r '.mcpServers.playwright.args | join(" ")' "$HOME/.claude.json")" == "claude mcp playwright" ]
  [ "$(hook_count)" -eq 1 ]
  [ -f "$HOME/.claude/skills/impeccable/SKILL.md" ]
  [ -f "$HOME/.claude/skills/caveman/SKILL.md" ]
  for id in dev impeccable rtk caveman context7 playwright; do
    [ -f "$DEV_HOME/claude/state/$id" ]
  done
  grep -qx 'preexisting=1' "$DEV_HOME/claude/state/rtk"
  ls -d "$DEV_HOME"/claude/backups/*-install
}

@test "context7 e gh sem login aparecem como ação manual, sem declarar sucesso" {
  run dev_cmd claude install --yes --component context7,gh
  [ "$status" -eq 0 ]
  [[ "$output" == *"context7"*"ação manual"* ]]
  [[ "$output" == *"gh"*"ação manual"*"sem login"* ]]
  [[ "$output" == *"/mcp"* ]]
  [[ "$output" == *"gh auth login"* ]]
}

@test "segunda execução do install não duplica plugin, MCP, hook nem skill" {
  run dev_cmd claude install --yes --no-reset --all
  [ "$status" -eq 0 ]
  local installs adds npx
  installs="$(calls_count 'plugin install')"
  adds="$(calls_count 'mcp add')"
  npx="$(calls_count '^npx')"
  run dev_cmd claude install --yes --no-reset --all
  [ "$status" -eq 0 ]
  [[ "$output" == *"nada a instalar"* ]]
  [ "$(calls_count 'plugin install')" -eq "$installs" ]
  [ "$(calls_count 'mcp add')" -eq "$adds" ]
  [ "$(calls_count '^npx')" -eq "$npx" ]
  [ "$(hook_count)" -eq 1 ]
  [ "$(jq 'length' "$FAKE_CLAUDE/plugins.json")" -eq 2 ]
}

caveman_hooks() {
  jq -r '[.hooks.SessionStart[]?.hooks[]?.command, .hooks.SubagentStart[]?.hooks[]?.command] | map(select(contains("caveman-hook"))) | .[]' \
    "$HOME/.claude/settings.json" 2>/dev/null || true
}

@test "caveman entra com as skills de voz e dois hooks do dev, sem o plugin completo" {
  run dev_cmd claude install --yes --component caveman
  [ "$status" -eq 0 ]
  run grep '^npx' "$CALLS"
  [[ "$output" == *"skills@$SKILLS_CLI_VERSION add JuliusBrussee/caveman@$CAVEMAN_VERSION"* ]]
  [[ "$output" == *"--skill caveman ultracave megacave"* ]]
  [[ "$output" == *"-a claude-code"* ]]
  ! grep -q 'plugin install caveman' "$CALLS"
  ! grep -qi caveman "$HOME/.claude.json" 2>/dev/null
  for skill in caveman ultracave megacave; do
    [ -f "$HOME/.claude/skills/$skill/SKILL.md" ]
  done
  local script="$DEV_HOME/claude/bin/caveman-hook"
  [ -x "$script" ]
  [ "$(jq -r '.hooks.SessionStart[0].hooks[0].command' "$HOME/.claude/settings.json")" == "\"$script\" session" ]
  [ "$(jq -r '.hooks.SubagentStart[0].hooks[0].command' "$HOME/.claude/settings.json")" == "\"$script\" subagent" ]
  run dev_cmd claude status --component caveman
  [[ "$output" == *"ligado em toda sessão e subagente"* ]]
}

@test "o hook do caveman entrega as regras da skill na sessão e, em JSON, ao subagente" {
  run dev_cmd claude install --yes --component caveman
  [ "$status" -eq 0 ]
  printf -- '---\nname: caveman\ndescription: x\n---\n# caveman\nRespond terse.\n' > "$HOME/.claude/skills/caveman/SKILL.md"
  local script="$DEV_HOME/claude/bin/caveman-hook"
  run "$script" session </dev/null
  [ "$status" -eq 0 ]
  [ "$output" == "$(printf 'CAVEMAN MODE ACTIVE — mode: caveman\n# caveman\nRespond terse.')" ]
  run "$script" subagent </dev/null
  [ "$status" -eq 0 ]
  [ "$(jq -r '.hookSpecificOutput.hookEventName' <<<"$output")" == SubagentStart ]
  [[ "$(jq -r '.hookSpecificOutput.additionalContext' <<<"$output")" == *"Respond terse."* ]]
  rm -rf "$HOME/.claude/skills/caveman"
  run "$script" session </dev/null
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "segunda instalação do caveman não duplica os hooks" {
  run dev_cmd claude install --yes --component caveman
  run dev_cmd claude update --yes --component caveman
  [ "$status" -eq 0 ]
  [ "$(caveman_hooks | wc -l)" -eq 2 ]
}

@test "o plugin completo do Caveman é trocado pelas skills e hooks do dev" {
  echo '[{"name":"caveman","ref":"v5.1.0"}]' > "$FAKE_CLAUDE/markets.json"
  echo '[{"id":"caveman@caveman","version":"5.1.0","scope":"user","enabled":true}]' > "$FAKE_CLAUDE/plugins.json"
  mkdir -p "$HOME/.claude/hooks" "$HOME/.claude/.caveman-sessions"
  echo x > "$HOME/.claude/hooks/caveman-statusline.sh"
  echo 1 > "$HOME/.claude/.caveman-active"
  echo '{"theme":"dark","statusLine":{"type":"command","command":"bash ~/.claude/hooks/caveman-statusline.sh"}}' > "$HOME/.claude/settings.json"
  run dev_cmd claude install --yes --no-reset --component caveman
  [ "$status" -eq 0 ]
  grep -q 'plugin uninstall caveman@caveman' "$CALLS"
  grep -q 'plugin marketplace remove caveman' "$CALLS"
  [ ! -e "$HOME/.claude/hooks/caveman-statusline.sh" ]
  [ ! -e "$HOME/.claude/.caveman-active" ]
  [ ! -e "$HOME/.claude/.caveman-sessions" ]
  ! jq -e '.statusLine' "$HOME/.claude/settings.json"
  [ "$(jq -r .theme "$HOME/.claude/settings.json")" == dark ]
  [ "$(caveman_hooks | wc -l)" -eq 2 ]
  [ -f "$HOME/.claude/skills/caveman/SKILL.md" ]
}

@test "o reset preserva os hooks do caveman e o uninstall os tira" {
  run dev_cmd claude install --yes --component caveman
  [ "$status" -eq 0 ]
  jq '.hooks.Stop = [{hooks: [{type: "command", command: "echo outro"}]}]' "$HOME/.claude/settings.json" > "$BATS_TEST_TMPDIR/s.json"
  mv "$BATS_TEST_TMPDIR/s.json" "$HOME/.claude/settings.json"
  run dev_cmd claude reset --yes
  [ "$status" -eq 0 ]
  [ "$(caveman_hooks | wc -l)" -eq 2 ]
  ! jq -e '.hooks.Stop' "$HOME/.claude/settings.json"
  run dev_cmd claude uninstall --yes --component caveman
  [ "$status" -eq 0 ]
  [ -z "$(caveman_hooks)" ]
  [ ! -e "$DEV_HOME/claude/bin/caveman-hook" ]
  [ ! -e "$HOME/.claude/skills/caveman" ]
}

@test "impeccable entra no escopo do usuário sem hook, e os subagentes dele são do dev" {
  run dev_cmd claude install --yes --component impeccable
  [ "$status" -eq 0 ]
  run grep '^npx' "$CALLS"
  [[ "$output" == *"impeccable@$IMPECCABLE_VERSION install -y --providers=claude --scope=user --no-hooks"* ]]
  grep -q 'impeccable-documenter.md' "$DEV_HOME/claude/state/impeccable"
  run dev_cmd claude reset --plan
  [[ "$output" != *"impeccable-documenter"* ]]
}

@test "a falha de um componente não impede os outros e o install sai com erro" {
  export FAKE_NPX_FAIL="impeccable@"
  run dev_cmd claude install --yes --no-reset --component impeccable,caveman,context7
  [ "$status" -ne 0 ]
  [[ "$output" == *"impeccable"*"falhou"* ]]
  [ -f "$HOME/.claude/skills/caveman/SKILL.md" ]
  grep -q 'plugin install context7@claude-plugins-official' "$CALLS"
  [ ! -f "$DEV_HOME/claude/state/impeccable" ]
}

@test "install troca, com --yes, um servidor playwright de outra instalação" {
  echo '{"mcpServers":{"playwright":{"type":"stdio","command":"npx","args":["@playwright/mcp@latest"]}}}' > "$HOME/.claude.json"
  run dev_cmd claude install --yes --no-reset --component playwright
  [ "$status" -eq 0 ]
  grep -q 'mcp remove playwright --scope user' "$CALLS"
  [ "$(jq -r '.mcpServers.playwright.command' "$HOME/.claude.json")" == "$ROOT/dev" ]
}

@test "o servidor Playwright usa o Chrome do dev, sem janela e com perfil em memória" {
  run dev_cmd claude install --yes --component playwright
  [ "$status" -eq 0 ]
  : > "$CALLS"
  run dev_cmd claude mcp playwright
  run grep '^node' "$CALLS"
  [[ "$output" == *"@playwright/mcp/cli.js"* ]]
  [[ "$output" == *"--executable-path $DEV_HOME/runtime/chrome/$CHROME_VERSION/chrome-linux64/chrome"* ]]
  [[ "$output" == *"--headless"* ]]
  [[ "$output" == *"--isolated"* ]]
  [[ "$output" != *"--no-sandbox"* ]]
  echo 'BROWSER_NO_SANDBOX=1' >> "$DEV_HOME/config"
  : > "$CALLS"
  run dev_cmd claude mcp playwright
  grep -q -- '--no-sandbox' "$CALLS"
}

@test "o servidor Playwright não sobe sem o pacote e não escreve na saída padrão" {
  run --separate-stderr dev_cmd claude mcp playwright
  [ "$status" -ne 0 ]
  [ -z "$output" ]
}

@test "o rtk baixado pelo dev fica no runtime, com link no PATH, e sai no uninstall" {
  rm "$STUBS_BIN/rtk"
  mkdir -p "$BATS_TEST_TMPDIR/rtkpkg" "$HOME/.local/bin"
  cp "$BATS_TEST_TMPDIR/bin/gh" /dev/null
  # O tarball falso traz o mesmo rtk falso dos outros testes.
  fake_rtk
  mv "$STUBS_BIN/rtk" "$BATS_TEST_TMPDIR/rtkpkg/rtk"
  tar -czf "$BATS_TEST_TMPDIR/rtk.tgz" -C "$BATS_TEST_TMPDIR/rtkpkg" rtk
  run libraries '
    source "$DEV_ROOT/lib/claude.sh"
    download() { printf "%s\n" "'"$BATS_TEST_TMPDIR"'/rtk.tgz"; }
    PATH="$HOME/.local/bin:$PATH"
    CLAUDE_YES=1
    claude_rtk_install
    readlink -f "$HOME/.local/bin/rtk"
    claude_state_get rtk preexisting
    claude_rtk_remove
    [[ -e "$HOME/.local/bin/rtk" ]] && echo "link ficou"
    true
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"$DEV_HOME/runtime/rtk/$RTK_VERSION/rtk"* ]]
  [[ "$output" != *"link ficou"* ]]
  [ ! -d "$DEV_HOME/runtime/rtk" ]
}

@test "um rtk que não responde ao rtk gain não recebe o hook" {
  cat > "$STUBS_BIN/rtk" <<'SH'
#!/bin/sh
[ "$1" = "--version" ] && echo "rtk 0.3.0" && exit 0
exit 2
SH
  chmod +x "$STUBS_BIN/rtk"
  run dev_cmd claude install --yes --component rtk
  [[ "$output" == *"não é o Rust Token Killer"* ]]
  [ ! -f "$HOME/.claude/settings.json" ] || [ "$(hook_count)" -eq 0 ]
}

@test "status e doctor não instalam nada" {
  local before
  before="$(snapshot)"
  run dev_cmd claude status
  [ "$status" -eq 0 ]
  run dev_cmd claude doctor
  [[ "$output" == *"SISTEMA"* ]]
  [[ "$output" == *"COMPONENTES"* ]]
  [ "$(snapshot)" == "$before" ]
  [ "$(calls_count 'install')" -eq 0 ]
}

@test "doctor aponta MCP duplicado e configuração de outras instalações" {
  foreign_config
  echo '{"mcpServers":{"context7":{"type":"http","url":"https://mcp.context7.com/mcp"}}}' > "$HOME/.claude.json"
  echo '[{"id":"context7@claude-plugins-official","version":"1","scope":"user","enabled":true}]' > "$FAKE_CLAUDE/plugins.json"
  run dev_cmd claude doctor
  [[ "$output" == *"context7 aparece duas vezes"* ]]
  [[ "$output" == *"de outras instalações"* ]]
  [[ "$output" == *"dev claude reset"* ]]
}

@test "operações simultâneas são bloqueadas pelo lock" {
  mkdir -p "$DEV_HOME/claude"
  exec 8>"$DEV_HOME/claude/lock"
  flock 8
  run dev_cmd claude install --yes --all
  exec 8>&-
  [ "$status" -ne 0 ]
  [[ "$output" == *"outra operação do dev claude está em andamento"* ]]
}

# --------------------------------------------------------------------- reset

@test "reset tira o que veio de outras instalações e preserva login, histórico e projetos" {
  foreign_config
  run dev_cmd claude reset --yes
  [ "$status" -eq 0 ]
  grep -q 'plugin uninstall thing@other --scope user' "$CALLS"
  grep -q 'plugin marketplace remove other' "$CALLS"
  grep -q 'mcp remove old --scope user' "$CALLS"
  ! grep -q 'x@builtin' "$CALLS"
  ! grep -q 'marketplace remove claude-plugins-official' "$CALLS"
  [ ! -e "$HOME/.claude/skills/old-skill" ]
  [ -f "$HOME/.claude/skills/synced/keep" ]
  [ ! -e "$HOME/.claude/commands/old.md" ]
  [ ! -e "$HOME/.claude/agents/old-agent.md" ]
  [ ! -e "$HOME/.claude/hooks/old-hook.sh" ]
  [ ! -e "$HOME/.claude/CLAUDE.md" ]
  run jq -c '{theme, model, hooks, statusLine, extraKnownMarketplaces}' "$HOME/.claude/settings.json"
  [ "$output" == '{"theme":"dark","model":"opus","hooks":null,"statusLine":null,"extraKnownMarketplaces":{}}' ]
  [ "$(cat "$HOME/.claude/.credentials.json")" == '{"token":"t"}' ]
  [ -f "$HOME/.claude/history.jsonl" ]
  [ -f "$HOME/.claude/projects/p1/session.jsonl" ]
  [ "$(jq -c .oauthAccount "$HOME/.claude.json")" == '{"x":1}' ]
}

@test "reset preserva o que o dev instalou: hook do rtk, @RTK.md, skills e MCP" {
  run dev_cmd claude install --yes --no-reset --all
  [ "$status" -eq 0 ]
  foreign_config
  # foreign_config reescreve o settings.json e o CLAUDE.md: devolve o que é do rtk.
  rtk init -g --auto-patch
  echo '{"oauthAccount":{"x":1},"mcpServers":{"old":{"command":"old"},"playwright":{"type":"stdio","command":"'"$ROOT"'/dev","args":["claude","mcp","playwright"]}}}' > "$HOME/.claude.json"
  run dev_cmd claude reset --yes
  [ "$status" -eq 0 ]
  [ "$(hook_count)" -eq 1 ]
  [ "$(jq '[.hooks[][] | .hooks[]] | length' "$HOME/.claude/settings.json")" -eq 1 ]
  [ "$(cat "$HOME/.claude/CLAUDE.md")" == "@RTK.md" ]
  [ -f "$HOME/.claude/skills/impeccable/SKILL.md" ]
  [ -f "$HOME/.claude/agents/impeccable-documenter.md" ]
  [ -f "$HOME/.claude/skills/caveman/SKILL.md" ]
  ! grep -q 'mcp remove playwright' "$CALLS"
  ! grep -q 'plugin uninstall dev@dev' "$CALLS"
}

@test "reset sem terminal e sem --yes não remove nada" {
  foreign_config
  local before
  before="$(snapshot)"
  run dev_cmd claude reset
  [ "$status" -ne 0 ]
  [[ "$output" == *"só com --yes"* ]]
  [ "$(snapshot)" == "$before" ]
}

@test "reset --only escolhe os tipos" {
  foreign_config
  run dev_cmd claude reset --yes --only skills,commands
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/skills/old-skill" ]
  [ ! -e "$HOME/.claude/commands/old.md" ]
  [ -f "$HOME/.claude/agents/old-agent.md" ]
  [ -f "$HOME/.claude/CLAUDE.md" ]
  jq -e '.hooks' "$HOME/.claude/settings.json"
  ! grep -q 'plugin uninstall' "$CALLS"
  run dev_cmd claude reset --yes --only nada
  [ "$status" -ne 0 ]
}

@test "sem backup, o reset não remove nada" {
  foreign_config
  mkdir -p "$DEV_HOME/claude"
  : > "$DEV_HOME/claude/backups"
  run dev_cmd claude reset --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"o backup falhou"* ]]
  [ -e "$HOME/.claude/skills/old-skill" ]
  ! grep -q 'plugin uninstall' "$CALLS"
}

@test "install --reset tira as configurações antigas antes de instalar" {
  foreign_config
  run dev_cmd claude install --yes --reset --component caveman
  [ "$status" -eq 0 ]
  [[ "$output" == *"RESET"* ]]
  [ ! -e "$HOME/.claude/skills/old-skill" ]
  [ -f "$HOME/.claude/skills/caveman/SKILL.md" ]
}

@test "install sem --reset e sem terminal só aponta o reset" {
  foreign_config
  run dev_cmd claude install --yes --component caveman
  [ "$status" -eq 0 ]
  [[ "$output" == *"dev claude reset"* ]]
  [ -e "$HOME/.claude/skills/old-skill" ]
}

# ---------------------------------------------------------- backup e restore

@test "backup fica só com o usuário e confere com o MANIFEST" {
  foreign_config
  run dev_cmd claude backup
  [ "$status" -eq 0 ]
  local dir
  dir="$(ls -d "$DEV_HOME"/claude/backups/*-manual)"
  [ "$(stat -c %a "$dir")" == 700 ]
  [ "$(stat -c %a "$DEV_HOME/claude/backups")" == 700 ]
  [ "$(stat -c %a "$dir/MANIFEST")" == 600 ]
  [ -z "$(find "$dir" -perm /077 -type f)" ]
  [ -f "$dir/files/claude/settings.json" ]
  [ -f "$dir/files/claude/skills/old-skill/SKILL.md" ]
  [ ! -e "$dir/files/claude/.credentials.json" ]
  [ ! -e "$dir/files/claude/history.jsonl" ]
  [ "$(jq -c 'keys' "$dir/files/mcp.json")" == '["mcpServers"]' ]
  grep -q '^reason=manual' "$dir/MANIFEST"
  grep -q 'files/claude/settings.json' "$dir/MANIFEST"
  (cd "$dir" && sed -n '/^files:$/,$p' MANIFEST | tail -n +2 | sha256sum -c --quiet -)
}

@test "restore devolve a configuração e guarda a atual antes" {
  foreign_config
  run dev_cmd claude reset --yes
  [ "$status" -eq 0 ]
  local id
  id="$(basename "$(ls -d "$DEV_HOME"/claude/backups/*-reset)")"
  run dev_cmd claude restore
  [[ "$output" == *"$id"* ]]
  run dev_cmd claude restore "$id" --yes
  [ "$status" -eq 0 ]
  [ -f "$HOME/.claude/skills/old-skill/SKILL.md" ]
  [ "$(cat "$HOME/.claude/CLAUDE.md")" == "Regra antiga" ]
  [ "$(jq -r '.hooks.Stop[0].hooks[0].command' "$HOME/.claude/settings.json")" == "echo foreign" ]
  [ "$(jq -r '.mcpServers.old.command' "$HOME/.claude.json")" == "old-mcp" ]
  [ "$(jq -c .oauthAccount "$HOME/.claude.json")" == '{"x":1}' ]
  ls -d "$DEV_HOME"/claude/backups/*-pre-restore
}

@test "restore recusa backup corrompido e backup inexistente" {
  foreign_config
  run dev_cmd claude backup
  local dir
  dir="$(ls -d "$DEV_HOME"/claude/backups/*-manual)"
  echo mudou >> "$dir/files/claude/settings.json"
  run dev_cmd claude restore "$(basename "$dir")" --yes
  [ "$status" -ne 0 ]
  [[ "$output" == *"corrompido"* ]]
  run dev_cmd claude restore nao-existe --yes
  [ "$status" -ne 0 ]
}

# ----------------------------------------------------------------- uninstall

@test "uninstall seletivo tira só o componente e não apaga o rtk que já existia" {
  run dev_cmd claude install --yes --no-reset --all
  [ "$status" -eq 0 ]
  run dev_cmd claude uninstall --component caveman,rtk --yes
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/skills/caveman" ]
  [ -f "$HOME/.claude/skills/impeccable/SKILL.md" ]
  [ -x "$STUBS_BIN/rtk" ]
  [ "$(hook_count)" -eq 0 ]
  [ ! -f "$DEV_HOME/claude/state/caveman" ]
  [ ! -f "$DEV_HOME/claude/state/rtk" ]
  [ -f "$DEV_HOME/claude/state/impeccable" ]
}

@test "uninstall remove plugins, MCP e subagentes do dev" {
  run dev_cmd claude install --yes --no-reset --all
  run dev_cmd claude uninstall --yes
  [ "$status" -eq 0 ]
  grep -q 'plugin uninstall dev@dev' "$CALLS"
  grep -q 'plugin marketplace remove dev' "$CALLS"
  grep -q 'mcp remove playwright --scope user' "$CALLS"
  [ ! -e "$HOME/.claude/agents/impeccable-documenter.md" ]
  [ ! -d "$DEV_HOME/runtime/playwright-mcp" ]
  [ -x "$DEV_HOME/runtime/chrome/$CHROME_VERSION/chrome-linux64/chrome" ]
}

# ------------------------------------------------------------ edição de JSON

@test "json_edit não trunca o arquivo quando o jq falha" {
  printf '{"a": 1,,}\n' > "$HOME/.claude/settings.json"
  run libraries '
    source "$DEV_ROOT/lib/claude.sh"
    json_edit "$HOME/.claude/settings.json" "del(.x)"
  '
  [ "$status" -ne 0 ]
  [ "$(cat "$HOME/.claude/settings.json")" == '{"a": 1,,}' ]
}

@test "o plugin do dev e o marketplace são válidos" {
  jq -e '.name == "dev" and .plugins[0].source == "./claude-plugin"' "$ROOT/.claude-plugin/marketplace.json"
  jq -e '.name == "dev" and (.version | length > 0)' "$ROOT/claude-plugin/.claude-plugin/plugin.json"
  for command in status doctor help; do
    [ -f "$ROOT/claude-plugin/commands/$command.md" ]
  done
  grep -q '^name: dev-environment' "$ROOT/claude-plugin/skills/dev-environment/SKILL.md"
}

@test "as versões das ferramentas de IA estão fixadas" {
  [[ "$RTK_SHA256_X86_64" =~ ^[0-9a-f]{64}$ ]]
  [[ "$RTK_SHA256_AARCH64" =~ ^[0-9a-f]{64}$ ]]
  [[ "$PLAYWRIGHT_MCP_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
  [[ "$IMPECCABLE_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
  [[ "$CAVEMAN_VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
  [[ "$SKILLS_CLI_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

# ------------------------------------------------------- limpeza do dev agent

# Projeto como o antigo dev agent deixava, mais o que é do usuário.
legacy_project() {
  local p="$TEST_PROJECT"
  project_conf "APP=moodle"
  mkdir -p "$p/.claude/skills/dev" "$p/.claude/skills/tlc-spec-driven" "$p/.claude/skills/minha-skill" \
           "$p/.claude/skills/impeccable" "$p/.claude/agents" "$p/.specs" "$p/.impeccable"
  printf -- '---\nname: dev\n---\n<!-- generated-by: dev agent -->\n' > "$p/.claude/skills/dev/SKILL.md"
  echo x > "$p/.claude/skills/tlc-spec-driven/SKILL.md"
  echo x > "$p/.claude/skills/minha-skill/SKILL.md"
  echo x > "$p/.claude/skills/impeccable/SKILL.md"
  printf -- '---\nname: dev-worker\n---\n<!-- generated-by: dev agent -->\n' > "$p/.claude/agents/dev-worker.md"
  echo x > "$p/.claude/agents/meu-agente.md"
  echo x > "$p/.claude/agents/impeccable-documenter.md"
  echo spec > "$p/.specs/STATE.md"
  echo '{}' > "$p/.impeccable/config.json"
  echo produto > "$p/PRODUCT.md"
  printf '<!-- >>> dev agent -->\n## Feature workflow\nUse o TLC.\n<!-- <<< dev agent -->\n\n# Regras do time\nUse PSR-12.\n' > "$p/CLAUDE.md"
  cat > "$p/.mcp.json" <<'JSON'
{"mcpServers":{"dev-playwright":{"command":"dev","args":["browser","mcp","x"]},
 "dev-context7":{"command":"dev","args":["context7","mcp"]},
 "meu-mcp":{"command":"node","args":["s.js"]}}}
JSON
  cat > "$p/.claude/settings.json" <<'JSON'
{"permissions":{"allow":["Bash(dev gate *)","Bash(dev test *)","Bash(make *)"],"deny":["Bash(php *)"]},
 "model":"opus","effortLevel":"high","env":{"A":"1"}}
JSON
  cat > "$p/.claude/settings.local.json" <<'JSON'
{"enabledMcpjsonServers":["dev-playwright","dev-context7","meu-mcp","github"],
 "hooks":{"Stop":[{"hooks":[{"type":"command","command":"\"${CLAUDE_PROJECT_DIR}/.claude/skills/impeccable/scripts/impeccable\" hook"}]},
                  {"hooks":[{"type":"command","command":"echo meu"}]}]}}
JSON
}

@test "clean --plan lista o que o dev agent gerou e não muda nada" {
  legacy_project
  local before
  before="$(snapshot)"
  cd "$TEST_PROJECT"
  run dev_cmd claude clean --plan
  [ "$status" -eq 0 ]
  [[ "$output" == *".claude/skills/dev"* ]]
  [[ "$output" == *"tlc-spec-driven"* ]]
  [[ "$output" == *"dev-worker.md"* ]]
  [[ "$output" == *"dev-playwright"* ]]
  [[ "$output" != *"meu-agente"* ]]
  [[ "$output" != *"minha-skill"* ]]
  [ "$(snapshot)" == "$before" ]
}

@test "clean tira só o que o dev agent gerou e preserva o que é do usuário" {
  legacy_project
  cd "$TEST_PROJECT"
  run dev_cmd claude clean --yes
  [ "$status" -eq 0 ]
  local p="$TEST_PROJECT"
  [ ! -e "$p/.claude/skills/dev" ]
  [ ! -e "$p/.claude/skills/tlc-spec-driven" ]
  [ ! -e "$p/.claude/agents/dev-worker.md" ]
  [ ! -e "$p/.claude/skills/impeccable" ]
  [ ! -e "$p/.claude/agents/impeccable-documenter.md" ]
  [ -f "$p/.claude/skills/minha-skill/SKILL.md" ]
  [ -f "$p/.claude/agents/meu-agente.md" ]
  [ -f "$p/.specs/STATE.md" ]
  [ -f "$p/.impeccable/config.json" ]
  [ -f "$p/PRODUCT.md" ]
  [ "$(cat "$p/CLAUDE.md")" == "$(printf '\n# Regras do time\nUse PSR-12.')" ]
  [ "$(jq -c '.mcpServers | keys' "$p/.mcp.json")" == '["meu-mcp"]' ]
  [ "$(jq -c . "$p/.claude/settings.json")" == '{"permissions":{"allow":["Bash(make *)"]},"env":{"A":"1"}}' ]
  [ "$(jq -c '.enabledMcpjsonServers' "$p/.claude/settings.local.json")" == '["meu-mcp"]' ]
  [ "$(jq -c '[.hooks.Stop[].hooks[].command]' "$p/.claude/settings.local.json")" == '["echo meu"]' ]
  ls -d "$DEV_HOME"/claude/backups/*-clean-test-site
}

@test "clean --keep-impeccable mantém a cópia do Impeccable no projeto" {
  legacy_project
  cd "$TEST_PROJECT"
  run dev_cmd claude clean --yes --keep-impeccable
  [ "$status" -eq 0 ]
  [ -f "$TEST_PROJECT/.claude/skills/impeccable/SKILL.md" ]
  [ -f "$TEST_PROJECT/.claude/agents/impeccable-documenter.md" ]
  grep -q 'impeccable/scripts/impeccable' "$TEST_PROJECT/.claude/settings.local.json"
  [ ! -e "$TEST_PROJECT/.claude/skills/dev" ]
}

@test "restore devolve ao projeto os arquivos que o clean tirou" {
  legacy_project
  local copy="$BATS_TEST_TMPDIR/original"
  cp -a "$TEST_PROJECT" "$copy"
  cd "$TEST_PROJECT"
  run dev_cmd claude clean --yes
  [ "$status" -eq 0 ]
  local id
  id="$(basename "$(ls -d "$DEV_HOME"/claude/backups/*-clean-test-site)")"
  run dev_cmd claude restore "$id" --yes
  [ "$status" -eq 0 ]
  diff -r "$copy/.claude" "$TEST_PROJECT/.claude"
  diff "$copy/.mcp.json" "$TEST_PROJECT/.mcp.json"
  diff "$copy/CLAUDE.md" "$TEST_PROJECT/CLAUDE.md"
}

@test "clean fora de um projeto e sem terminal recusa" {
  run dev_cmd claude clean --yes
  [ "$status" -ne 0 ]
  legacy_project
  cd "$TEST_PROJECT"
  run dev_cmd claude clean
  [ "$status" -ne 0 ]
  [[ "$output" == *"só com --yes"* ]]
  [ -e "$TEST_PROJECT/.claude/skills/dev" ]
}

@test "clean num projeto sem o dev agent não faz nada" {
  project_conf "APP=wordpress"
  cd "$TEST_PROJECT"
  run dev_cmd claude clean --yes
  [ "$status" -eq 0 ]
  [[ "$output" == *"nada do antigo dev agent"* ]]
  [ ! -d "$DEV_HOME/claude/backups" ]
}

# ------------------------------------------------------------ clean --all

# Dados que o Claude Code guarda do projeto, de uma subpasta e de um vizinho.
claude_project_data() {
  local p="$TEST_PROJECT" key
  key="$(printf '%s' "$p" | sed 's/[^A-Za-z0-9]/-/g')"
  mkdir -p "$HOME/.claude/projects/$key/memory" "$HOME/.claude/projects/$key-app" "$HOME/.claude/projects/outro"
  echo s > "$HOME/.claude/projects/$key/s.jsonl"
  echo m > "$HOME/.claude/projects/$key/memory/MEMORY.md"
  echo s > "$HOME/.claude/projects/$key-app/s.jsonl"
  echo o > "$HOME/.claude/projects/outro/o.jsonl"
  jq -n --arg p "$p" '{oauthAccount: {x: 1},
    projects: {($p): {allowedTools: ["a"]}, ($p + "/app"): {}, ($p + "-vizinho"): {keep: 1}}}' > "$HOME/.claude.json"
  printf '%s\n' "{\"display\":\"a\",\"project\":\"$p\"}" '{"display":"b","project":"/outro"}' \
    "{\"display\":\"c\",\"project\":\"$p/app\"}" > "$HOME/.claude/history.jsonl"
  printf '# Escrito pelo dev.\n/*\n!/dev.conf\n\n# Claude Code — acrescentado pelo dev agent\n!/.claude/\n!/CLAUDE.md\n\n# impeccable: contexto\n!/PRODUCT.md\n\n# docs\n!/docs/\n' \
    > "$p/.gitignore"
  mkdir -p "$p/app" "$p/docs/agents" "$p/docs/adr" "$p/.scratch/feature/issues" "$p/.claude/worktrees/agent-x/.specs"
  echo code > "$p/app/x.php"
  echo doc > "$p/docs/d.md"
  echo github > "$p/docs/agents/issue-tracker.md"
  echo adr > "$p/docs/adr/0001.md"
  echo issue > "$p/.scratch/feature/issues/1.md"
  echo glossario > "$p/GLOSSARY.md"
}

@test "clean --all leva o projeto ao zero e preserva código, docs e os outros projetos" {
  legacy_project
  claude_project_data
  local key
  key="$(printf '%s' "$TEST_PROJECT" | sed 's/[^A-Za-z0-9]/-/g')"
  cd "$TEST_PROJECT"
  run dev_cmd claude clean --all --plan
  [ "$status" -eq 0 ]
  [[ "$output" == *"DO ZERO, SEM NADA DE IA"* ]]
  [[ "$output" == *"só este projeto"* ]]
  [[ "$output" == *"2 prompt(s)"* ]]
  [ -d "$TEST_PROJECT/.specs" ]
  run dev_cmd claude clean --all --yes
  [ "$status" -eq 0 ]
  for path in .claude .mcp.json CLAUDE.md .specs .impeccable PRODUCT.md GLOSSARY.md docs/agents docs/adr .scratch; do
    [ ! -e "$TEST_PROJECT/$path" ]
  done
  [ -f "$TEST_PROJECT/app/x.php" ]
  [ -f "$TEST_PROJECT/docs/d.md" ]
  [ -f "$TEST_PROJECT/dev.conf" ]
  [ "$(cat "$TEST_PROJECT/.gitignore")" == "$(printf '# Escrito pelo dev.\n/*\n!/dev.conf\n\n# docs\n!/docs/')" ]
  [ ! -e "$HOME/.claude/projects/$key" ]
  [ ! -e "$HOME/.claude/projects/$key-app" ]
  [ -f "$HOME/.claude/projects/outro/o.jsonl" ]
  [ "$(jq -c '.projects | keys' "$HOME/.claude.json")" == "[\"$TEST_PROJECT-vizinho\"]" ]
  [ "$(jq -c .oauthAccount "$HOME/.claude.json")" == '{"x":1}' ]
  [ "$(cat "$HOME/.claude/history.jsonl")" == '{"display":"b","project":"/outro"}' ]
}

@test "restore desfaz o clean --all, inclusive sessões, ~/.claude.json e histórico" {
  legacy_project
  claude_project_data
  local copy="$BATS_TEST_TMPDIR/copia"
  mkdir -p "$copy"
  cp -a "$TEST_PROJECT" "$copy/project"
  cp -a "$HOME" "$copy/home"
  cd "$TEST_PROJECT"
  run dev_cmd claude clean --all --yes
  [ "$status" -eq 0 ]
  local id
  id="$(basename "$(ls -d "$DEV_HOME"/claude/backups/*-clean-test-site)")"
  run dev_cmd claude restore "$id" --yes
  [ "$status" -eq 0 ]
  diff -r "$copy/project" "$TEST_PROJECT"
  diff -r "$copy/home/.claude/projects" "$HOME/.claude/projects"
  diff <(jq -S . "$copy/home/.claude.json") <(jq -S . "$HOME/.claude.json")
  diff <(sort "$copy/home/.claude/history.jsonl") <(sort "$HOME/.claude/history.jsonl")
}

# ------------------------------------------- instruções no CLAUDE.md global

dev_block_count() { grep -c '^<!-- >>> dev claude -->$' "$HOME/.claude/CLAUDE.md" || true; }

@test "install cria o CLAUDE.md global com o bloco do dev quando ele não existe" {
  [ ! -e "$HOME/.claude/CLAUDE.md" ]
  run dev_cmd claude install --yes --component dev,context7,impeccable
  [ "$status" -eq 0 ]
  [ "$(dev_block_count)" -eq 1 ]
  grep -q 'Context7' "$HOME/.claude/CLAUDE.md"
  grep -q 'impeccable' "$HOME/.claude/CLAUDE.md"
  grep -q 'Playwright' "$HOME/.claude/CLAUDE.md"
}

@test "o bloco do dev só cita Context7 e Impeccable selecionados e segue a seleção" {
  run dev_cmd claude install --yes --component dev
  [ "$status" -eq 0 ]
  ! grep -q 'Context7' "$HOME/.claude/CLAUDE.md"
  ! grep -q 'impeccable' "$HOME/.claude/CLAUDE.md"
  grep -q 'Playwright' "$HOME/.claude/CLAUDE.md"
  run dev_cmd claude install --yes --component context7
  [ "$status" -eq 0 ]
  grep -q 'Context7' "$HOME/.claude/CLAUDE.md"
  [ "$(dev_block_count)" -eq 1 ]
  run dev_cmd claude uninstall --yes --component context7
  ! grep -q 'Context7' "$HOME/.claude/CLAUDE.md"
  run dev_cmd claude status --component dev
  [[ "$output" != *"sem as instruções atuais"* ]]
}

@test "o bloco do dev entra no fim do CLAUDE.md global sem tocar no resto e não duplica" {
  printf '# Minhas regras\nResponda em português.\n@RTK.md\n' > "$HOME/.claude/CLAUDE.md"
  run dev_cmd claude install --yes --component dev
  [ "$status" -eq 0 ]
  run dev_cmd claude install --yes --component dev
  [ "$status" -eq 0 ]
  [[ "$output" == *"nada a instalar"* ]]
  [ "$(dev_block_count)" -eq 1 ]
  [ "$(head -3 "$HOME/.claude/CLAUDE.md")" == "$(printf '# Minhas regras\nResponda em português.\n@RTK.md')" ]
}

@test "um bloco do dev desatualizado é trocado pelo atual" {
  run dev_cmd claude install --yes --component dev
  printf '# Minhas regras\n<!-- >>> dev claude -->\nvelho\n<!-- <<< dev claude -->\n' > "$HOME/.claude/CLAUDE.md"
  run dev_cmd claude status --component dev
  [[ "$output" == *"sem as instruções atuais"* ]]
  run dev_cmd claude install --yes --component dev
  [ "$status" -eq 0 ]
  ! grep -q '^velho$' "$HOME/.claude/CLAUDE.md"
  [ "$(dev_block_count)" -eq 1 ]
  grep -q '^# Minhas regras$' "$HOME/.claude/CLAUDE.md"
}

@test "o reset mantém o bloco do dev e o @RTK.md e tira o resto do CLAUDE.md global" {
  run dev_cmd claude install --yes --no-reset --component dev,rtk
  [ "$status" -eq 0 ]
  printf 'Regra antiga\n%s\n' "$(cat "$HOME/.claude/CLAUDE.md")" > "$HOME/.claude/CLAUDE.md"
  run dev_cmd claude reset --yes --only instructions
  [ "$status" -eq 0 ]
  ! grep -q 'Regra antiga' "$HOME/.claude/CLAUDE.md"
  grep -qx '@RTK.md' "$HOME/.claude/CLAUDE.md"
  [ "$(dev_block_count)" -eq 1 ]
  run dev_cmd claude reset --plan
  [[ "$output" != *"CLAUDE.md"* ]]
}

@test "o uninstall do dev tira só o bloco dele; o CLAUDE.md do projeto não é tocado" {
  echo '# Projeto' > "$TEST_PROJECT/CLAUDE.md"
  printf '# Minhas regras\n' > "$HOME/.claude/CLAUDE.md"
  run dev_cmd claude install --yes --component dev
  run dev_cmd claude uninstall --yes --component dev
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/.claude/CLAUDE.md")" == "# Minhas regras" ]
  [ "$(cat "$TEST_PROJECT/CLAUDE.md")" == "# Projeto" ]
  rm "$HOME/.claude/CLAUDE.md"
  run dev_cmd claude install --yes --component dev
  run dev_cmd claude uninstall --yes --component dev
  [ ! -e "$HOME/.claude/CLAUDE.md" ]
}

# ------------------------------------------------------------ próximo passo

@test "status e doctor terminam dizendo o próximo passo" {
  run dev_cmd claude status
  [[ "$output" == *"PRÓXIMO PASSO"* ]]
  [[ "$output" == *"dev claude install   (mostra o plano"* ]]
  run dev_cmd claude install --yes --no-reset --component dev,impeccable,rtk,caveman,playwright
  [ "$status" -eq 0 ]
  run dev_cmd claude status --component dev,impeccable,rtk,caveman,playwright
  [[ "$output" == *"tudo em dia; nada a fazer"* ]]
  run dev_cmd claude doctor --component dev,context7
  [[ "$output" == *"dev claude install   (mostra o plano"* ]]
  run dev_cmd claude install --yes --component context7
  run dev_cmd claude doctor --component dev,context7
  [[ "$output" == *"só faltam as ações manuais"* ]]
}

# ------------------------------------------------------------------ init

# Roda o dev num terminal de mentira (script), respondendo às perguntas.
dev_tty() {
  local answers="$1"; shift
  printf '%b' "$answers" | PATH="$(guard_ports):$PATH" script -qec "$ROOT/dev $*" /dev/null
}

init_ready() {
  run dev_cmd claude install --yes --no-reset --component impeccable
  [ "$status" -eq 0 ]
  project_conf "APP=moodle"
  cd "$TEST_PROJECT"
}

@test "init pede as ferramentas globais antes e só roda num projeto" {
  run dev_cmd claude init
  [ "$status" -ne 0 ]
  project_conf "APP=moodle"
  cd "$TEST_PROJECT"
  run dev_cmd claude init
  [ "$status" -ne 0 ]
  [[ "$output" == *"dev claude install"* ]]
}

@test "init sem terminal lista o que falta e os comandos, sem abrir nada" {
  init_ready
  run dev_cmd claude init
  [ "$status" -eq 0 ]
  [[ "$output" == *"○  /init"* ]]
  [[ "$output" == *"/impeccable init"* ]]
  [[ "$output" != *"setup-matt-pocock"* ]]
  ! grep -q '^claude /init' "$CALLS"
  [ ! -e "$TEST_PROJECT/CLAUDE.md" ]
}

@test "init reconhece os passos feitos pelos arquivos que cada um grava" {
  init_ready
  printf '# Projeto\n' > CLAUDE.md
  echo x > PRODUCT.md
  run dev_cmd claude init
  [ "$status" -eq 0 ]
  [[ "$output" == *"projeto pronto"* ]]
  [[ "$output" == *"✔  /init"* ]]
  [[ "$output" == *"✔  /impeccable init"* ]]
}

@test "init num terminal abre o Claude Code em cada passo, na ordem, e confere" {
  command -v script >/dev/null || skip "sem o script do util-linux"
  init_ready
  run dev_tty 's\ns\ns\n' claude init
  [ "$status" -eq 0 ]
  [[ "$output" == *"projeto pronto"* ]]
  run grep -E '^claude /' "$CALLS"
  [ "${lines[0]}" == "claude /init" ]
  [ "${lines[1]}" == "claude /impeccable init" ]
  [ "${#lines[@]}" -eq 2 ]
  [ -f "$TEST_PROJECT/PRODUCT.md" ]
}

@test "init de projeto sem telas pula o Impeccable e lembra a escolha" {
  command -v script >/dev/null || skip "sem o script do util-linux"
  init_ready
  run dev_tty 's\nn\n' claude init
  [ "$status" -eq 0 ]
  [ ! -e "$TEST_PROJECT/PRODUCT.md" ]
  run dev_cmd claude init
  [[ "$output" == *"projeto pronto"* ]]
  [[ "$output" == *"pulado: sem telas"* ]]
  run dev_cmd claude init --impeccable --plan
  [[ "$output" == *"pulado"* ]]
  run dev_cmd claude init --impeccable
  [[ "$output" == *"○  /impeccable init"* ]]
}

@test "init para no passo que não terminou e retoma dele depois" {
  command -v script >/dev/null || skip "sem o script do util-linux"
  init_ready
  export FAKE_INIT_FAIL=1
  run dev_tty 's\ns\n' claude init
  [ "$status" -ne 0 ]
  [[ "$output" == *"/init não terminou"* ]]
  ! grep -q '^claude /impeccable init' "$CALLS"
}

# ----------------------------------------------------------- aposentados

@test "o Matt Pocock instalado pelo dev sai no próximo install" {
  echo '[{"id":"mattpocock-skills@claude-plugins-official","version":"1.3.1","scope":"user","enabled":true}]' > "$FAKE_CLAUDE/plugins.json"
  mkdir -p "$DEV_HOME/claude/state"
  printf 'method=plugin\nplugin=mattpocock-skills@claude-plugins-official\n' > "$DEV_HOME/claude/state/mattpocock"
  run dev_cmd claude status --component dev
  [[ "$output" == *"mattpocock"*"saiu do dev"* ]]
  [[ "$output" == *"dev claude install   (mostra o plano"* ]]
  run dev_cmd claude install --yes --no-reset --component dev
  [ "$status" -eq 0 ]
  grep -q 'plugin uninstall mattpocock-skills@claude-plugins-official' "$CALLS"
  [ ! -f "$DEV_HOME/claude/state/mattpocock" ]
}

@test "um Matt Pocock que o usuário instalou sozinho não é tocado pelo install" {
  echo '[{"id":"mattpocock-skills@claude-plugins-official","version":"1.3.1","scope":"user","enabled":true}]' > "$FAKE_CLAUDE/plugins.json"
  run dev_cmd claude install --yes --no-reset --component dev
  [ "$status" -eq 0 ]
  ! grep -q 'plugin uninstall mattpocock' "$CALLS"
}

# -------------------------------------------------------------- /dev:spec

@test "a skill spec do plugin do dev segue o TLC enxuto e dá o crédito" {
  local skill="$ROOT/claude-plugin/skills/spec/SKILL.md"
  grep -q '^name: spec$' "$skill"
  grep -q 'TLC Spec-Driven (Tech Leads Club, Felipe Rodrigues, CC-BY-4.0)' "$skill"
  grep -q 'AskUserQuestion' "$skill"
  grep -q 'QUANDO <evento>, O SISTEMA DEVE' "$skill"
  grep -q 'dev test' "$skill"
  ! grep -qi 'python' "$skill"
  [ "$(wc -c < "$skill")" -lt 10000 ]
}

@test "a skill spec segue sozinha até o PR: menus, branch, revisor, dev pr e permissões" {
  local skill="$ROOT/claude-plugin/skills/spec/SKILL.md"
  local tools
  tools="$(sed -n 's/^allowed-tools: //p' "$skill")"
  for rule in 'Bash(dev test:*)' 'Bash(dev lint:*)' 'Bash(dev pr:*)' 'Bash(git commit:*)' \
              'Bash(git push:*)' 'Bash(rtk git commit:*)' 'Bash(rtk git push:*)'; do
    [[ "$tools" == *"$rule"* ]]
  done
  grep -q '`Aprovar` e `Ajustar`' "$skill"
  grep -q 'crie `feat/<feature>` (`git switch -c`), sem perguntar' "$skill"
  grep -q 'subagente `dev:reviewer`' "$skill"
  grep -q 'dev lint --changed && dev test --changed' "$skill"
  grep -q 'dev test --since <base>' "$skill"
  grep -q '${CLAUDE_SKILL_DIR}/review/<APP>.md' "$skill"
  [ -f "$ROOT/claude-plugin/skills/spec/review/moodle.md" ]
  [ -f "$ROOT/claude-plugin/skills/spec/review/wordpress.md" ]
  grep -q 'checklist da aplicação' "$ROOT/claude-plugin/agents/reviewer.md"
  grep -q 'dev pr --title' "$skill"
  grep -q 'Sem `dev.conf`, o fluxo termina aqui' "$skill"
  grep -q 'nunca use `--admin` ou bypass' "$skill"
  local agent="$ROOT/claude-plugin/agents/reviewer.md"
  grep -q '^name: reviewer$' "$agent"
  grep -qx 'tools: Read, Grep, Glob, Bash' "$agent"
  grep -q 'merge-base' "$agent"
  grep -q 'sem achados' "$agent"
}

@test "o bloco do CLAUDE.md global aponta o /dev:spec para features" {
  run dev_cmd claude install --yes --component dev
  [ "$status" -eq 0 ]
  grep -q '/dev:spec' "$HOME/.claude/CLAUDE.md"
  grep -q 'português do Brasil' "$HOME/.claude/CLAUDE.md"
}

@test "uma versão nova do plugin do dev é aplicada pelo install" {
  run dev_cmd claude install --yes --component dev
  jq '(.[] | select(.id == "dev@dev") | .version) = "0.0.1"' "$FAKE_CLAUDE/plugins.json" > "$BATS_TEST_TMPDIR/p.json"
  mv "$BATS_TEST_TMPDIR/p.json" "$FAKE_CLAUDE/plugins.json"
  run dev_cmd claude status --component dev
  [[ "$output" == *"este repositório traz o"* ]]
  run dev_cmd claude install --yes --component dev
  [ "$status" -eq 0 ]
  grep -q 'plugin update dev@dev' "$CALLS"
}

@test "o dev deixa as respostas em português pela chave language, sem trocar uma escolha do usuário" {
  run dev_cmd claude install --yes --component dev
  [ "$status" -eq 0 ]
  [ "$(jq -r .language "$HOME/.claude/settings.json")" == "Brazilian Portuguese" ]
  run dev_cmd claude uninstall --yes --component dev
  [ "$(jq -r '.language // "nenhum"' "$HOME/.claude/settings.json")" == nenhum ]
  echo '{"language":"spanish"}' > "$HOME/.claude/settings.json"
  run dev_cmd claude install --yes --component dev
  [ "$(jq -r .language "$HOME/.claude/settings.json")" == spanish ]
  run dev_cmd claude uninstall --yes --component dev
  [ "$(jq -r .language "$HOME/.claude/settings.json")" == spanish ]
}

# ------------------------------------------------------ .gitignore do projeto

ai_files() {
  touch CLAUDE.md PRODUCT.md CLAUDE.local.md
  mkdir -p .specs/f .claude/worktrees/a .impeccable/live
  touch .specs/f/spec.md .claude/settings.json .claude/settings.local.json .claude/worktrees/a/x \
        .impeccable/config.json .impeccable/hook.cache.json .impeccable/live/config.json .impeccable/live/shot.png
}

@test "init grava no .gitignore o que vai para o git e o que fica local" {
  init_ready
  git init -q
  printf '# Escrito pelo dev.\n/*\n!/.gitignore\n!/dev.conf\n' > .gitignore
  ai_files
  run dev_cmd claude init
  [ "$status" -eq 0 ]
  [[ "$output" == *".gitignore com as regras de IA"* ]]
  for path in CLAUDE.md PRODUCT.md .specs/f/spec.md .claude/settings.json .impeccable/config.json .impeccable/live/config.json; do
    ! git check-ignore -q "$path"
  done
  for path in CLAUDE.local.md .claude/settings.local.json .claude/worktrees/a/x .impeccable/hook.cache.json .impeccable/live/shot.png; do
    git check-ignore -q "$path"
  done
  head -2 .gitignore | grep -qx '/\*'
}

@test "o bloco do .gitignore não duplica e não mexe no resto; o clean --all o tira" {
  init_ready
  printf 'vendor/\n' > .gitignore
  run dev_cmd claude init
  run dev_cmd claude init
  [ "$(grep -c '^# >>> dev claude' .gitignore)" -eq 1 ]
  [ "$(head -1 .gitignore)" == "vendor/" ]
  [[ "$output" == *"✔  .gitignore"* ]]
  run dev_cmd claude init --plan
  [[ "$output" == *"✔  .gitignore"* ]]
  run dev_cmd claude clean --all --yes
  [ "$status" -eq 0 ]
  [ "$(cat .gitignore)" == "vendor/" ]
}

@test "init --plan mostra a falta do bloco sem gravar o .gitignore" {
  init_ready
  printf 'vendor/\n' > .gitignore
  run dev_cmd claude init --plan
  [[ "$output" == *"○  .gitignore"* ]]
  [ "$(cat .gitignore)" == "vendor/" ]
  [[ "$output" != *"projeto pronto"* ]]
}

# ------------------------------------------------------- versões fixadas
# Cópia do dev com um versions.sh só do teste: o upgrade grava nele, nunca no
# do repositório. O dev é copiado (o DEV_ROOT sai do caminho real dele); o
# resto são links.
isolated_root() {
  ISO_ROOT="$BATS_TEST_TMPDIR/root"
  mkdir -p "$ISO_ROOT"
  local entry
  for entry in "$ROOT"/* "$ROOT"/.claude-plugin; do
    case "${entry##*/}" in
      dev|versions.sh) cp -p "$entry" "$ISO_ROOT/" ;;
      *)               ln -s "$entry" "$ISO_ROOT/" ;;
    esac
  done
}

dev_iso() { PATH="$(guard_ports):$PATH" "$ISO_ROOT/dev" "$@" </dev/null; }

# Funções do dev claude carregadas da cópia, para testar uma de cada vez.
iso_lib() {
  bash -c '
    set -euo pipefail
    DEV_ROOT="$1"; export DEV_ROOT
    source "$DEV_ROOT/versions.sh"
    source "$DEV_ROOT/lib/common.sh"
    source "$DEV_ROOT/lib/claude.sh"
    eval "$2"
  ' _ "$ISO_ROOT" "$1" </dev/null
}

# Internet falsa: cada URL responde com o arquivo de mesmo caminho em $WEB, ou
# 404. FAKE_WEB_DOWN simula a origem fora do ar.
fake_web() {
  export WEB="$BATS_TEST_TMPDIR/web"
  mkdir -p "$WEB"
  cat > "$STUBS_BIN/curl" <<'SH'
#!/usr/bin/env bash
printf 'curl %s\n' "$*" >> "$CALLS"
out="" write="" url=""
while (( $# )); do
  case "$1" in
    -o) out="$2"; shift ;;
    -w) write="$2"; shift ;;
    --max-time|--retry|--retry-delay) shift ;;
    http*) url="$1" ;;
  esac
  shift
done
[[ -n "${FAKE_WEB_DOWN:-}" && "$url" == *"$FAKE_WEB_DOWN"* ]] && exit 7
file="$WEB/${url#*://}"
if [[ -f "$file" ]]; then
  if [[ -n "$out" ]]; then cat "$file" > "$out"; elif [[ -z "$write" ]]; then cat "$file"; fi
  [[ -n "$write" ]] && printf '200'
  exit 0
fi
[[ -n "$write" ]] && { printf '404'; exit 0; }
exit 22
SH
  chmod +x "$STUBS_BIN/curl"
}

web() { mkdir -p "$(dirname "$WEB/$1")"; printf '%s\n' "$2" > "$WEB/$1"; }

# Publica uma versão no npm falso; a última publicada é a "latest".
npm_publish() {
  web "registry.npmjs.org/$1/$2" "{\"version\":\"$2\"}"
  web "registry.npmjs.org/$1/latest" "{\"version\":\"$2\"}"
}

# Publica uma release no GitHub falso; a última é a "latest".
gh_release() {
  web "api.github.com/repos/$1/releases/tags/$2" "{\"tag_name\":\"$2\"}"
  web "api.github.com/repos/$1/releases/latest" "{\"tag_name\":\"$2\"}"
}

SHA_X86=$(printf 'a%.0s' {1..64})
SHA_ARM=$(printf 'b%.0s' {1..64})

rtk_release() {
  gh_release rtk-ai/rtk "v$1"
  web "github.com/rtk-ai/rtk/releases/download/v$1/checksums.txt" \
"$SHA_ARM  rtk-aarch64-unknown-linux-musl.tar.gz
cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc  rtk-oss-x86_64-unknown-linux-musl.tar.gz
$SHA_X86  rtk-x86_64-unknown-linux-musl.tar.gz"
}

# A origem de cada ferramenta com a versão fixada hoje como a última.
web_current() {
  npm_publish impeccable "$IMPECCABLE_VERSION"
  npm_publish @playwright/mcp "$PLAYWRIGHT_MCP_VERSION"
  npm_publish skills "$SKILLS_CLI_VERSION"
  gh_release JuliusBrussee/caveman "$CAVEMAN_VERSION"
  rtk_release "$RTK_VERSION"
}

versions_setup() {
  isolated_root
  fake_web
  web_current
}

@test "a versão nova vai para o versions.sh com o comentário na mesma coluna" {
  versions_setup
  before="$(grep '^IMPECCABLE_VERSION=' "$ISO_ROOT/versions.sh")"
  run iso_lib 'claude_version_pin IMPECCABLE_VERSION 4.13.10; printf "%s\n" "$IMPECCABLE_VERSION"'
  [ "$status" -eq 0 ]
  [ "$output" == "4.13.10" ]
  after="$(grep '^IMPECCABLE_VERSION=' "$ISO_ROOT/versions.sh")"
  [[ "$after" == 'IMPECCABLE_VERSION="4.13.10"'* ]]
  # O comentário fica na mesma coluna e igual.
  [ "${#before}" -eq "${#after}" ]
  [ "${before#*#}" == "${after#*#}" ]
  diff <(grep -v '^IMPECCABLE_VERSION=' "$ROOT/versions.sh") <(grep -v '^IMPECCABLE_VERSION=' "$ISO_ROOT/versions.sh")
  # O versions.sh do repositório não muda.
  grep -q "^IMPECCABLE_VERSION=\"$IMPECCABLE_VERSION\"" "$ROOT/versions.sh"
}

@test "a linha guardada volta igual ao versions.sh e ao processo" {
  versions_setup
  run iso_lib 'line="$(claude_version_line CAVEMAN_VERSION)"
    claude_version_pin CAVEMAN_VERSION v9.0.0
    claude_version_restore CAVEMAN_VERSION "$line"
    printf "%s\n" "$CAVEMAN_VERSION"'
  [ "$status" -eq 0 ]
  [ "$output" == "$CAVEMAN_VERSION" ]
  cmp "$ROOT/versions.sh" "$ISO_ROOT/versions.sh"
}

@test "a última versão vem do npm e do GitHub, sem o v da tag" {
  versions_setup
  npm_publish impeccable 4.13.0
  gh_release JuliusBrussee/caveman v5.2.0
  run iso_lib 'claude_version_latest impeccable; claude_version_latest caveman'
  [ "$status" -eq 0 ]
  [ "$output" == $'4.13.0\n5.2.0' ]
}

@test "versão inexistente e origem fora do ar têm respostas diferentes" {
  versions_setup
  run iso_lib 'claude_version_exists impeccable 9.9.9'
  [ "$status" -eq 1 ]
  run iso_lib 'claude_version_exists rtk "${RTK_VERSION}"'
  [ "$status" -eq 0 ]
  FAKE_WEB_DOWN=registry.npmjs.org run iso_lib 'claude_version_exists impeccable 9.9.9'
  [ "$status" -eq 2 ]
  FAKE_WEB_DOWN=registry.npmjs.org run iso_lib 'claude_version_latest impeccable'
  [ "$status" -ne 0 ]
}

@test "os sha256 do RTK saem do checksums.txt da release, só os do binário principal" {
  versions_setup
  rtk_release 1.4.0
  run iso_lib 'claude_rtk_checksums 1.4.0'
  [ "$status" -eq 0 ]
  [ "$output" == "x86_64 $SHA_X86"$'\n'"aarch64 $SHA_ARM" ]
  web "github.com/rtk-ai/rtk/releases/download/v1.4.0/checksums.txt" "$SHA_X86  rtk-x86_64-unknown-linux-musl.tar.gz"
  run iso_lib 'claude_rtk_checksums 1.4.0'
  [ "$status" -ne 0 ]
}

@test "outdated lista fixada e última de cada ferramenta e o comando das atrasadas" {
  versions_setup
  npm_publish impeccable 4.99.0
  rtk_release 9.0.0
  npm_publish skills 9.9.9
  before="$(snapshot)"
  run dev_iso claude outdated
  [ "$status" -eq 0 ]
  [[ "$output" == *"impeccable   ${IMPECCABLE_VERSION}, saiu a 4.99.0"* ]]
  [[ "$output" == *"rtk          ${RTK_VERSION}, saiu a 9.0.0"* ]]
  [[ "$output" == *"caveman      ${CAVEMAN_VERSION#v}, a última"* ]]
  [[ "$output" == *"playwright   ${PLAYWRIGHT_MCP_VERSION}, a última"* ]]
  [[ "$output" == *"skills       ${SKILLS_CLI_VERSION}, saiu a 9.9.9"* ]]
  [[ "$output" == *"claude upgrade impeccable"* ]]
  [[ "$output" == *"claude upgrade rtk"* ]]
  [[ "$output" != *"claude upgrade caveman"* ]]
  [[ "$output" == *"troque SKILLS_CLI_VERSION no versions.sh"* ]]
  cmp "$ROOT/versions.sh" "$ISO_ROOT/versions.sh"
  [ "$before" == "$(snapshot)" ]
}

@test "outdated com tudo em dia diz isso" {
  versions_setup
  run dev_iso claude outdated
  [ "$status" -eq 0 ]
  [[ "$output" == *"todas na última versão publicada"* ]]
  [[ "$output" != *"claude upgrade"* ]]
}

@test "outdated marca a origem que não responde e segue com as outras" {
  versions_setup
  rtk_release 9.0.0
  FAKE_WEB_DOWN=registry.npmjs.org run dev_iso claude outdated
  [ "$status" -eq 0 ]
  [[ "$output" == *"impeccable   ${IMPECCABLE_VERSION}; a origem não respondeu"* ]]
  [[ "$output" == *"rtk          ${RTK_VERSION}, saiu a 9.0.0"* ]]
  [[ "$output" == *"caveman      ${CAVEMAN_VERSION#v}, a última"* ]]
}

pinned_line() { grep "^$1=" "$ISO_ROOT/versions.sh"; }

# A cópia do dev como um repositório git, para o diff do upgrade.
iso_git() {
  git -C "$ISO_ROOT" init -q
  git -C "$ISO_ROOT" add versions.sh
  git -C "$ISO_ROOT" -c user.name=t -c user.email=t@t commit -qm base
}

@test "upgrade com versão grava o versions.sh, instala e mostra o diff sem commitar" {
  versions_setup
  iso_git
  run dev_iso claude install --yes --no-reset --component impeccable
  npm_publish impeccable 88.0.0
  run dev_iso claude upgrade --yes impeccable@88.0.0
  [ "$status" -eq 0 ]
  pinned_line IMPECCABLE_VERSION | grep -q '^IMPECCABLE_VERSION="88.0.0"'
  grep -qx 'version: 88.0.0' "$HOME/.claude/skills/impeccable/SKILL.md"
  grep -q 'npx .*impeccable@88.0.0 install' "$CALLS"
  [[ "$output" == *"impeccable   ${IMPECCABLE_VERSION} → 88.0.0"* ]]
  [[ "$output" == *'+IMPECCABLE_VERSION="88.0.0"'* ]]
  [[ "$output" == *'commit -m "chore(claude): impeccable 88.0.0" versions.sh'* ]]
  [[ "$output" == *"reinicie o Claude Code"* ]]
  [ "$(git -C "$ISO_ROOT" rev-list --count HEAD)" -eq 1 ]
  grep -q '^version=88.0.0' "$DEV_HOME/claude/state/impeccable"
}

@test "upgrade do rtk grava também os sha256 das duas arquiteturas" {
  versions_setup
  run dev_iso claude install --yes --no-reset --component rtk
  rtk_release 1.4.0
  run dev_iso claude upgrade --yes rtk@v1.4.0
  [ "$status" -eq 0 ]
  pinned_line RTK_VERSION | grep -q '^RTK_VERSION="1.4.0"'
  [ "$(pinned_line RTK_SHA256_X86_64)" == "RTK_SHA256_X86_64=\"$SHA_X86\"" ]
  [ "$(pinned_line RTK_SHA256_AARCH64)" == "RTK_SHA256_AARCH64=\"$SHA_ARM\"" ]
  [[ "$output" == *"versão fixada trocada em"* ]]
}

@test "upgrade sem argumentos leva os instalados à última e pula os outros" {
  versions_setup
  run dev_iso claude install --yes --no-reset --component impeccable,caveman
  npm_publish impeccable 88.0.0
  gh_release JuliusBrussee/caveman v5.2.0
  npm_publish @playwright/mcp 0.0.99
  run dev_iso claude upgrade --yes
  [ "$status" -eq 0 ]
  pinned_line IMPECCABLE_VERSION | grep -q '"88.0.0"'
  pinned_line CAVEMAN_VERSION | grep -q '"v5.2.0"'
  grep -q 'JuliusBrussee/caveman@v5.2.0' "$CALLS"
  [ "$(pinned_line PLAYWRIGHT_MCP_VERSION)" == "$(grep '^PLAYWRIGHT_MCP_VERSION=' "$ROOT/versions.sh")" ]
  [[ "$output" == *"playwright   pulado: não foi instalado pelo dev"* ]]
  [[ "$output" == *"rtk          pulado: não foi instalado pelo dev"* ]]
}

@test "upgrade de um componente que o dev não instalou grava e instala" {
  versions_setup
  npm_publish impeccable 88.0.0
  run dev_iso claude upgrade --yes impeccable
  [ "$status" -eq 0 ]
  grep -qx 'version: 88.0.0' "$HOME/.claude/skills/impeccable/SKILL.md"
  [ -f "$DEV_HOME/claude/state/impeccable" ]
}

@test "upgrade para uma versão que não existe não muda nada" {
  versions_setup
  run dev_iso claude install --yes --no-reset --component impeccable
  : > "$CALLS"
  run dev_iso claude upgrade --yes impeccable@9.9.9
  [ "$status" -eq 1 ]
  [[ "$output" == *"a versão 9.9.9 não existe"* ]]
  cmp "$ROOT/versions.sh" "$ISO_ROOT/versions.sh"
  ! grep -q '^npx' "$CALLS"
}

@test "upgrade que falha devolve só as linhas do componente e segue com os outros" {
  versions_setup
  run dev_iso claude install --yes --no-reset --component impeccable,caveman
  npm_publish impeccable 88.0.0
  gh_release JuliusBrussee/caveman v5.2.0
  before="$(pinned_line IMPECCABLE_VERSION)"
  FAKE_NPX_FAIL="impeccable@88.0.0" run dev_iso claude upgrade --yes impeccable caveman
  [ "$status" -eq 1 ]
  [ "$(pinned_line IMPECCABLE_VERSION)" == "$before" ]
  pinned_line CAVEMAN_VERSION | grep -q '"v5.2.0"'
  [[ "$output" == *"a 88.0.0 falhou; o versions.sh voltou para a ${IMPECCABLE_VERSION}"* ]]
  [[ "$output" == *"claude update --component impeccable"* ]]
  [[ "$output" == *"caveman      ${CAVEMAN_VERSION#v} → 5.2.0"* ]]
}

@test "upgrade recusa componente sem versão fixada, desconhecido ou repetido" {
  versions_setup
  run dev_iso claude upgrade --yes gh
  [ "$status" -eq 1 ]
  [[ "$output" == *"o gh não tem versão fixada"*"impeccable rtk caveman playwright"* ]]
  run dev_iso claude upgrade --yes foo@1.0
  [ "$status" -eq 1 ]
  [[ "$output" == *"componente desconhecido: foo"* ]]
  run dev_iso claude upgrade --yes rtk rtk@1.4.0
  [ "$status" -eq 1 ]
  cmp "$ROOT/versions.sh" "$ISO_ROOT/versions.sh"
}

@test "upgrade --plan mostra a troca sem mudar nada" {
  versions_setup
  run dev_iso claude install --yes --no-reset --component impeccable
  npm_publish impeccable 88.0.0
  before="$(snapshot)"
  run dev_iso claude upgrade --plan impeccable
  [ "$status" -eq 0 ]
  [[ "$output" == *"${IMPECCABLE_VERSION} → 88.0.0"* ]]
  [[ "$output" == *"nada foi modificado"* ]]
  cmp "$ROOT/versions.sh" "$ISO_ROOT/versions.sh"
  [ "$before" == "$(snapshot)" ]
}

@test "upgrade para a versão já fixada não troca nem reinstala" {
  versions_setup
  run dev_iso claude install --yes --no-reset --component impeccable
  : > "$CALLS"
  run dev_iso claude upgrade --yes impeccable
  [ "$status" -eq 0 ]
  [[ "$output" == *"${IMPECCABLE_VERSION}, já é a fixada"* ]]
  cmp "$ROOT/versions.sh" "$ISO_ROOT/versions.sh"
  ! grep -q '^npx' "$CALLS"
}

@test "upgrade sem resposta da origem não muda o componente" {
  versions_setup
  run dev_iso claude install --yes --no-reset --component impeccable
  FAKE_WEB_DOWN=registry.npmjs.org run dev_iso claude upgrade --yes impeccable
  [ "$status" -eq 1 ]
  [[ "$output" == *"a origem não respondeu; fica na ${IMPECCABLE_VERSION}"* ]]
  cmp "$ROOT/versions.sh" "$ISO_ROOT/versions.sh"
  FAKE_WEB_DOWN=registry.npmjs.org run dev_iso claude upgrade --yes impeccable@88.0.0
  [ "$status" -eq 1 ]
  [[ "$output" == *"não consegui conferir a versão 88.0.0"* ]]
}

@test "a ajuda mostra upgrade e outdated e separa do update" {
  run dev_cmd claude help
  [ "$status" -eq 0 ]
  [[ "$output" == *"update              aplica as versões fixadas"* ]]
  [[ "$output" == *"outdated            versão fixada x última publicada"* ]]
  [[ "$output" == *"upgrade [id[@v]]    troca a versão fixada no versions.sh"* ]]
  run dev_cmd claude nada
  [[ "$output" == *"update | upgrade | outdated"* ]]
  run dev_cmd help
  [[ "$output" == *"claude upgrade"* && "$output" == *"claude outdated"* ]]
}

# ------------------------------------------------------------------ seleção

selection() { cat "$DEV_HOME/claude/selection"; }

@test "sem seleção gravada, o install instala só os obrigatórios e grava a seleção" {
  run dev_cmd claude install --yes --no-reset
  [ "$status" -eq 0 ]
  for id in dev playwright gh; do grep -qx "$id" "$DEV_HOME/claude/selection"; done
  [ "$(selection | wc -l)" -eq 3 ]
  [ -f "$DEV_HOME/claude/state/dev" ]
  [ ! -f "$DEV_HOME/claude/state/impeccable" ]
  [ ! -f "$DEV_HOME/claude/state/caveman" ]
}

@test "instalação de antes da seleção migra com os opcionais que o dev já instalou" {
  run dev_cmd claude install --yes --no-reset --all
  rm -f "$DEV_HOME/claude/selection" "$DEV_HOME/claude/state/caveman"
  run dev_cmd claude install --yes --no-reset
  [ "$status" -eq 0 ]
  selection | grep -qx impeccable
  selection | grep -qx rtk
  ! selection | grep -qx caveman
}

@test "install --all seleciona todos; --component acrescenta e o uninstall tira da seleção" {
  run dev_cmd claude install --yes --no-reset --component caveman
  [ "$status" -eq 0 ]
  [ "$(selection | tr '\n' ' ')" == "dev caveman playwright gh " ]
  run dev_cmd claude install --yes --no-reset --component impeccable
  selection | grep -qx caveman
  selection | grep -qx impeccable
  run dev_cmd claude uninstall --yes --component caveman
  [ "$status" -eq 0 ]
  ! selection | grep -qx caveman
  selection | grep -qx impeccable
  run dev_cmd claude uninstall --yes --component dev
  selection | grep -qx dev
  run dev_cmd claude install --yes --no-reset --all
  [ "$(selection | wc -l)" -eq "$(printf '%s\n' dev impeccable rtk caveman context7 playwright gh az | wc -l)" ]
  run dev_cmd claude uninstall --yes
  [ ! -f "$DEV_HOME/claude/selection" ]
}

@test "install --plan não grava a seleção" {
  run dev_cmd claude install --plan --all
  [ "$status" -eq 0 ]
  [ ! -f "$DEV_HOME/claude/selection" ]
}

@test "choose_many troca as marcas pelos números e confirma com Enter" {
  run script -qec "bash -c 'source \"$ROOT/lib/common.sh\"; choose_many pergunta b a b c > \"$BATS_TEST_TMPDIR/out\"'" /dev/null <<< $'1 2\n3\n\n'
  [ "$status" -eq 0 ]
  [ "$(tr '\n' ' ' < "$BATS_TEST_TMPDIR/out")" == "a c " ]
  run bash -c "source '$ROOT/lib/common.sh'; choose_many pergunta '' a b" </dev/null
  [ "$status" -ne 0 ]
}

@test "install num terminal mostra os obrigatórios e o menu dos opcionais e instala só o marcado" {
  run dev_tty '2\n\n1\n\n\n1\ns\n' claude install --no-reset
  [ "$status" -eq 0 ]
  [[ "$output" == *"obrigatórios: dev playwright gh"* ]]
  [[ "$output" == *"[ ] impeccable"* ]]
  [[ "$output" == *"[x] rtk"* ]]
  selection | grep -qx rtk
  [ -f "$DEV_HOME/claude/state/rtk" ]
  [ ! -f "$DEV_HOME/claude/state/impeccable" ]
}

@test "opcional desmarcado no menu sai no install" {
  run dev_cmd claude install --yes --no-reset --component rtk
  [ -f "$DEV_HOME/claude/state/rtk" ]
  run dev_tty '2\n\n1\n\n\n1\ns\n' claude install --no-reset
  [ "$status" -eq 0 ]
  [[ "$output" == *"rtk: desmarcado"* ]]
  [ ! -f "$DEV_HOME/claude/state/rtk" ]
  ! selection | grep -qx rtk
}

@test "opcional não selecionado aparece no status e no doctor sem pedir install" {
  run dev_cmd claude install --yes --no-reset
  [ "$status" -eq 0 ]
  run dev_cmd claude status
  [[ "$output" == *"caveman      não selecionado"* ]]
  [[ "$output" != *"rode: "* ]]
  run dev_cmd claude doctor
  [[ "$output" == *"impeccable   não selecionado"* ]]
  [[ "$output" != *"rode: "* ]]
}

# ----------------------------------------------------------------------- az

@test "az sem a extensão falta; com ela e sem login pede o login com device code" {
  run dev_cmd claude status --component az
  [[ "$output" == *"az 2.94.0, sem a extensão azure-devops"* ]]
  [[ "$output" == *"rode: "* ]]
  touch "$FAKE_AZ/ext"
  run dev_cmd claude status --component az
  [[ "$output" == *"azure-devops 1.0.12, sem login"* ]]
  [[ "$output" == *"az login --use-device-code --allow-no-subscriptions"* ]]
  FAKE_AZ_AUTH=0 run dev_cmd claude status --component az
  [[ "$output" == *"autenticado"* ]]
  AZURE_DEVOPS_EXT_PAT=x run dev_cmd claude status --component az
  [[ "$output" == *"autenticado"* ]]
}

@test "install do az que já existia acrescenta a extensão; o uninstall tira só a extensão" {
  run dev_cmd claude install --yes --component az
  [ "$status" -eq 0 ]
  grep -q 'az extension add --name azure-devops' "$CALLS"
  grep -qx 'preexisting=1' "$DEV_HOME/claude/state/az"
  selection | grep -qx az
  run dev_cmd claude uninstall --yes --component az
  [ "$status" -eq 0 ]
  grep -q 'az extension remove --name azure-devops' "$CALLS"
  [[ "$output" == *"o az que já existia antes do dev fica"* ]]
  ! grep -q 'apt-get' "$CALLS"
  [ ! -f "$DEV_HOME/claude/state/az" ]
}

@test "uninstall não tira a extensão azure-devops que o usuário já tinha" {
  touch "$FAKE_AZ/ext"
  run dev_cmd claude install --yes --component az
  run dev_cmd claude uninstall --yes --component az
  [ "$status" -eq 0 ]
  ! grep -q 'az extension remove' "$CALLS"
  [ -f "$FAKE_AZ/ext" ]
}

# ------------------------------------------------------------ padrão do PR

@test "install num terminal pergunta o padrão do PR da máquina e azure seleciona o az" {
  run dev_tty '\n2\n\nmaster\n3\ns\n' claude install --no-reset
  [ "$status" -eq 0 ]
  [[ "$output" == *"PULL REQUESTS"* ]]
  [[ "$output" == *"az selecionado"* ]]
  grep -qx 'GIT_PROVIDER=azure' "$DEV_HOME/config"
  grep -qx 'GIT_REMOTE=origin' "$DEV_HOME/config"
  grep -qx 'GIT_BASE=master' "$DEV_HOME/config"
  grep -qx 'PR_MODE=auto' "$DEV_HOME/config"
  selection | grep -qx az
  run dev_tty '\n1\n\n\n1\ns\n' claude install --no-reset
  [[ "$output" == *"azure      Azure DevOps, pelo az (atual)"* ]]
  [[ "$output" == *"auto       pronto"*"(atual)"* ]]
  grep -qx 'GIT_PROVIDER=azure' "$DEV_HOME/config"
  grep -qx 'GIT_BASE=master' "$DEV_HOME/config"
  grep -qx 'PR_MODE=auto' "$DEV_HOME/config"
}

@test "install recusado não grava o padrão do PR; --yes não pergunta" {
  run dev_tty '\n2\n\n\n1\nn\n' claude install --no-reset
  [ ! -f "$DEV_HOME/config" ] || ! grep -q GIT_PROVIDER "$DEV_HOME/config"
  run dev_cmd claude install --yes --no-reset
  [[ "$output" != *"PULL REQUESTS"* ]]
}
