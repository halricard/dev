#!/usr/bin/env bash
# Playwright MCP: o pacote @playwright/mcp na versão fixada, instalado com o
# npm do Node do dev em ~/.dev/runtime/playwright-mcp, sem scripts de
# instalação e sem baixar navegador: o servidor usa o Chrome for Testing do
# dev browser, o mesmo das suítes de teste. Fica registrado no escopo do
# usuário como "playwright", e o Claude Code o inicia por
# "dev claude mcp playwright".
#
# O navegador roda sem janela e com perfil só em memória (--isolated). Os
# endereços https://<projeto>.localhost abrem porque a autoridade local do dev
# está no banco de certificados do usuário, o mesmo que o Chrome lê.

CLAUDE_PLAYWRIGHT_MCP="playwright"

claude_playwright_title() { printf 'PLAYWRIGHT MCP\n'; }

claude_playwright_prefix() { printf '%s\n' "$DEV_RUNTIME/playwright-mcp/$PLAYWRIGHT_MCP_VERSION"; }
claude_playwright_cli()    { printf '%s\n' "$(claude_playwright_prefix)/node_modules/@playwright/mcp/cli.js"; }
claude_playwright_ready()  { [[ -f "$(claude_playwright_cli)" ]]; }

# O comando que o dev registra; o "dev" aponta para este repositório.
claude_playwright_command() { printf '%s claude mcp playwright\n' "$DEV_ROOT/dev"; }

claude_playwright_registered() {
  [[ "$(claude_mcp_command "$CLAUDE_PLAYWRIGHT_MCP")" == "$(claude_playwright_command)" ]]
}

claude_playwright_load_browser() {
  declare -F browser_installed >/dev/null && return 0
  # shellcheck source=lib/browser.sh
  source "$DEV_ROOT/lib/browser.sh"
}

claude_playwright_check() {
  claude_playwright_load_browser
  local package="pacote ausente" browser="navegador ausente" server="servidor não registrado" problems=0
  if claude_playwright_ready; then package="pacote $PLAYWRIGHT_MCP_VERSION"; else problems=$(( problems + 1 )); fi
  if browser_installed; then browser="Chrome $CHROME_VERSION"; else problems=$(( problems + 1 )); fi
  if claude_playwright_registered; then
    server="servidor registrado"
  else
    problems=$(( problems + 1 ))
    claude_mcp_has "$CLAUDE_PLAYWRIGHT_MCP" && server="servidor playwright de outra instalação"
  fi
  CHECK_DETAIL="$package · $browser · $server"
  if (( problems == 0 )); then
    CHECK_STATE="ok"
    if claude_plugin_installed "playwright@$CLAUDE_OFFICIAL_MARKETPLACE"; then
      CHECK_STATE="warn"
      CHECK_HINT="o plugin playwright do marketplace oficial também está instalado — tire com: $DEV claude reset --only plugins"
    fi
  elif claude_recorded playwright; then
    CHECK_STATE="broken"
  else
    CHECK_STATE="missing"
  fi
  return 0
}

claude_playwright_plan() {
  claude_playwright_load_browser
  claude_playwright_ready || info "playwright: @playwright/mcp@$PLAYWRIGHT_MCP_VERSION em ~/.dev/runtime/playwright-mcp"
  browser_installed || info "playwright: Chrome for Testing $CHROME_VERSION do dev (~200 MB, pede confirmação)"
  if ! claude_playwright_registered; then
    if claude_mcp_has "$CLAUDE_PLAYWRIGHT_MCP"; then
      info "playwright: troca o servidor playwright existente pelo do dev (pede confirmação)"
    else
      info "playwright: servidor MCP do usuário: $(claude_playwright_command)"
    fi
  fi
}

claude_playwright_install_package() {
  claude_playwright_ready && return 0
  local node prefix
  node="$(node_bin)" || { bad "o Node do dev não está instalado — rode: $DEV install"; return 1; }
  prefix="$(claude_playwright_prefix)"
  mkdir -p "$prefix"
  # --ignore-scripts: nenhum script de terceiros roda na instalação; o
  # Playwright também não baixa navegador.
  if ! claude_exec "@playwright/mcp $PLAYWRIGHT_MCP_VERSION" \
      env PATH="$(dirname "$node"):$PATH" PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 \
      "$(dirname "$node")/npm" install --prefix "$prefix" --ignore-scripts \
      --no-audit --no-fund --save-exact "@playwright/mcp@$PLAYWRIGHT_MCP_VERSION"; then
    rm -rf "$prefix"
    return 1
  fi
  claude_playwright_ready || { bad "o npm terminou sem $(claude_playwright_cli)"; return 1; }
}

claude_playwright_install() {
  claude_playwright_load_browser
  claude_playwright_install_package || return 1
  if ! browser_installed; then
    info "o Playwright MCP usa o navegador do dev: Chrome for Testing $CHROME_VERSION (~200 MB)"
    claude_confirm "baixar e instalar o navegador?" || { bad "sem navegador o servidor não abre páginas"; return 1; }
    ( install_browser ) || return 1
    browser_install_deps || warn "faltam bibliotecas do sistema; o Chrome pode não abrir — $DEV browser"
  fi
  if ! claude_playwright_registered; then
    if claude_mcp_has "$CLAUDE_PLAYWRIGHT_MCP"; then
      warn "já existe um servidor MCP playwright: $(claude_mcp_command "$CLAUDE_PLAYWRIGHT_MCP")"
      claude_confirm "trocar pelo do dev?" || { bad "servidor mantido; o do dev não foi registrado"; return 1; }
      claude_exec "remover o servidor playwright anterior" \
        claude mcp remove "$CLAUDE_PLAYWRIGHT_MCP" --scope user || return 1
    fi
    claude_exec "servidor MCP playwright" claude mcp add --scope user "$CLAUDE_PLAYWRIGHT_MCP" \
      -- "$DEV_ROOT/dev" claude mcp playwright || return 1
  fi
  claude_state_record playwright npm "$PLAYWRIGHT_MCP_VERSION"
  claude_state_set playwright mcp "$CLAUDE_PLAYWRIGHT_MCP"
}

claude_playwright_update() {
  local old
  old="$(claude_state_get playwright version)"
  claude_playwright_install || return 1
  if [[ -n "$old" && "$old" != "$PLAYWRIGHT_MCP_VERSION" ]]; then
    rm -rf "$DEV_RUNTIME/playwright-mcp/$old"
  fi
  return 0
}

claude_playwright_remove() {
  if claude_playwright_registered; then
    claude_exec "remover o servidor MCP playwright" claude mcp remove "$CLAUDE_PLAYWRIGHT_MCP" --scope user || return 1
  fi
  rm -rf "$DEV_RUNTIME/playwright-mcp"
  ok "Playwright MCP removido"
  hint "o Chrome for Testing fica (as suítes de navegador usam); tire com: $DEV browser remove"
}

# Argumentos do servidor, um por linha.
claude_playwright_args() {
  claude_playwright_load_browser
  printf '%s\n' --executable-path "$(chrome_bin)" --headless --isolated \
    --output-dir "$DEV_CACHE/playwright-mcp"
  browser_no_sandbox && printf '%s\n' --no-sandbox
  return 0
}

claude_playwright_serve() {
  claude_playwright_load_browser
  claude_playwright_ready && browser_installed \
    || die "o Playwright MCP do dev não está instalado — rode: $DEV claude install --component playwright"
  local node args=()
  node="$(node_bin)" || die "o Node do dev não está instalado — rode: $DEV install"
  mapfile -t args < <(claude_playwright_args)
  mkdir -p "$DEV_CACHE/playwright-mcp"
  export_node_env
  rm -rf "$DEV_TMP"
  exec "$node" "$(claude_playwright_cli)" "${args[@]}"
}
