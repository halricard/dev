#!/usr/bin/env bash
# Plugin do próprio dev: /dev:status, /dev:doctor, /dev:help e a skill que
# ensina o Claude Code a usar os comandos do dev nos projetos. O marketplace é
# este repositório (.claude-plugin/marketplace.json), adicionado pelo caminho.

CLAUDE_DEV_MARKETPLACE="dev"
CLAUDE_DEV_PLUGIN="dev@dev"

claude_dev_title() { printf 'PLUGIN DO DEV\n'; }

claude_dev_plugin_version() {
  jq -r '.version // ""' "$DEV_ROOT/claude-plugin/.claude-plugin/plugin.json" 2>/dev/null || true
}

claude_dev_check() {
  local version wanted
  if ! claude_plugin_installed "$CLAUDE_DEV_PLUGIN"; then
    CHECK_STATE="missing"
    return 0
  fi
  version="$(claude_plugin_field "$CLAUDE_DEV_PLUGIN" version)"
  wanted="$(claude_dev_plugin_version)"
  CHECK_DETAIL="plugin $version  /dev:status /dev:doctor /dev:help"
  if [[ "$(claude_plugin_field "$CLAUDE_DEV_PLUGIN" enabled)" == false ]]; then
    CHECK_STATE="warn"
    CHECK_DETAIL="plugin $version desativado"
    CHECK_HINT="ative com: claude plugin enable $CLAUDE_DEV_PLUGIN"
  elif [[ -n "$wanted" && "$version" != "$wanted" ]]; then
    CHECK_STATE="outdated"
    CHECK_DETAIL="plugin $version (este repositório traz o $wanted)"
  else
    CHECK_STATE="ok"
  fi
}

claude_dev_plan() {
  case "$CHECK_STATE" in
    outdated) info "dev: atualiza o plugin do dev para o $(claude_dev_plugin_version)" ;;
    *)        info "dev: marketplace local ${DEV_ROOT/#$HOME/\~} e plugin $CLAUDE_DEV_PLUGIN" ;;
  esac
}

claude_dev_install() {
  if [[ "$CHECK_STATE" == outdated ]]; then
    claude_dev_update
    return
  fi
  claude_marketplace_ensure "$CLAUDE_DEV_MARKETPLACE" "$DEV_ROOT" || return 1
  claude_plugin_install "$CLAUDE_DEV_PLUGIN" || return 1
  claude_state_record dev plugin "$(claude_dev_plugin_version)"
  claude_state_set dev plugin "$CLAUDE_DEV_PLUGIN"
}

claude_dev_update() {
  claude_marketplace_ensure "$CLAUDE_DEV_MARKETPLACE" "$DEV_ROOT" || return 1
  claude_exec "marketplace $CLAUDE_DEV_MARKETPLACE" claude plugin marketplace update "$CLAUDE_DEV_MARKETPLACE" || return 1
  if claude_plugin_installed "$CLAUDE_DEV_PLUGIN"; then
    claude_exec "plugin $CLAUDE_DEV_PLUGIN" claude plugin update "$CLAUDE_DEV_PLUGIN" --scope user || return 1
  else
    claude_plugin_install "$CLAUDE_DEV_PLUGIN" || return 1
  fi
  claude_state_record dev plugin "$(claude_dev_plugin_version)"
  claude_state_set dev plugin "$CLAUDE_DEV_PLUGIN"
}

claude_dev_remove() {
  claude_plugin_remove "$CLAUDE_DEV_PLUGIN" || return 1
  if line_in "$CLAUDE_DEV_MARKETPLACE" < <(claude_marketplace_names); then
    claude_exec "remover o marketplace $CLAUDE_DEV_MARKETPLACE" \
      claude plugin marketplace remove "$CLAUDE_DEV_MARKETPLACE" || return 1
  fi
}
