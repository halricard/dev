#!/usr/bin/env bash
# Documentação atualizada de bibliotecas pelo plugin oficial do Context7, que
# liga o servidor MCP hospedado (mcp.context7.com) por HTTP: nada roda na
# máquina e não há chave para guardar. O login é OAuth, feito pelo usuário no
# /mcp do Claude Code quando o servidor pedir; o dev nunca o automatiza.

CLAUDE_CONTEXT7_PLUGIN="context7@$CLAUDE_OFFICIAL_MARKETPLACE"

claude_context7_title() { printf 'CONTEXT7\n'; }

claude_context7_check() {
  if ! claude_plugin_installed "$CLAUDE_CONTEXT7_PLUGIN"; then
    CHECK_STATE="missing"
    if claude_mcp_has context7; then
      CHECK_DETAIL="servidor MCP context7 avulso, fora do plugin oficial"
      CHECK_HINT="o install põe o plugin; o reset tira o servidor avulso para não aparecer duas vezes"
    fi
    return 0
  fi
  # O dev não lê credenciais, então não sabe se o login foi feito: o estado
  # fica como ação manual, sem declarar sucesso.
  CHECK_STATE="action"
  CHECK_DETAIL="plugin oficial, MCP hospedado; login uma vez pelo /mcp"
  CHECK_HINT="login do Context7: no Claude Code, /mcp → context7 → Authenticate"
  if [[ "$(claude_plugin_field "$CLAUDE_CONTEXT7_PLUGIN" enabled)" == false ]]; then
    CHECK_STATE="warn"
    CHECK_DETAIL="plugin desativado"
    CHECK_HINT="ative com: claude plugin enable $CLAUDE_CONTEXT7_PLUGIN"
  elif claude_mcp_has context7; then
    CHECK_STATE="warn"
    CHECK_DETAIL="plugin oficial e também um servidor MCP context7 avulso"
    CHECK_HINT="tire o avulso: $DEV claude reset --only mcp"
  fi
}

claude_context7_plan() {
  info "context7: plugin $CLAUDE_CONTEXT7_PLUGIN (MCP hospedado; login OAuth manual)"
}

claude_context7_install() {
  claude_marketplace_ensure "$CLAUDE_OFFICIAL_MARKETPLACE" "$CLAUDE_OFFICIAL_SOURCE" || return 1
  claude_plugin_install "$CLAUDE_CONTEXT7_PLUGIN" || return 1
  claude_state_record context7 plugin
  claude_state_set context7 plugin "$CLAUDE_CONTEXT7_PLUGIN"
}

claude_context7_update() {
  claude_exec "marketplace $CLAUDE_OFFICIAL_MARKETPLACE" \
    claude plugin marketplace update "$CLAUDE_OFFICIAL_MARKETPLACE" || return 1
  claude_exec "plugin $CLAUDE_CONTEXT7_PLUGIN" \
    claude plugin update "$CLAUDE_CONTEXT7_PLUGIN" --scope user
}

claude_context7_remove() { claude_plugin_remove "$CLAUDE_CONTEXT7_PLUGIN"; }
