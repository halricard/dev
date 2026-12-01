#!/usr/bin/env bash
# Skills de engenharia do Matt Pocock (to-spec, to-tickets, implement, tdd,
# code-review, ask-matt…), pelo plugin do marketplace oficial do Claude Code,
# que é o caminho indicado no README do projeto. O plugin se atualiza sozinho;
# o marketplace oficial fixa o commit. O /setup-matt-pocock-skills (rastreador de
# issues, rótulos) é por repositório e fica a critério de cada projeto.

CLAUDE_MATTPOCOCK_PLUGIN="mattpocock-skills@$CLAUDE_OFFICIAL_MARKETPLACE"

claude_mattpocock_title() { printf 'MATT POCOCK SKILLS\n'; }

# Skills que o plugin instalado declara.
claude_mattpocock_skills() {
  local path
  path="$(claude_plugin_field "$CLAUDE_MATTPOCOCK_PLUGIN" installPath)"
  [[ -n "$path" && -f "$path/.claude-plugin/plugin.json" ]] || return 0
  jq -r '.skills // [] | .[] | split("/") | last' "$path/.claude-plugin/plugin.json" 2>/dev/null || true
}

claude_mattpocock_check() {
  if ! claude_plugin_installed "$CLAUDE_MATTPOCOCK_PLUGIN"; then
    CHECK_STATE="missing"
    return 0
  fi
  local count
  count="$(claude_mattpocock_skills | grep -c . || true)"
  CHECK_STATE="ok"
  CHECK_DETAIL="plugin $(claude_plugin_field "$CLAUDE_MATTPOCOCK_PLUGIN" version)${count:+, $count skills}"
  CHECK_HINT="por repositório, se quiser rastreador de issues: /setup-matt-pocock-skills"
  if [[ "$(claude_plugin_field "$CLAUDE_MATTPOCOCK_PLUGIN" enabled)" == false ]]; then
    CHECK_STATE="warn"
    CHECK_DETAIL="plugin desativado"
    CHECK_HINT="ative com: claude plugin enable $CLAUDE_MATTPOCOCK_PLUGIN"
  elif claude_skill_present to-spec || claude_skill_present grill-me; then
    # O README avisa: plugin e cópia do skills.sh juntos dão cada skill duas vezes.
    CHECK_STATE="warn"
    CHECK_HINT="há cópias das skills em ~/.claude/skills além do plugin — $DEV claude reset --only skills"
  fi
}

claude_mattpocock_plan() {
  info "mattpocock: plugin $CLAUDE_MATTPOCOCK_PLUGIN (marketplace oficial)"
}

claude_mattpocock_install() {
  claude_marketplace_ensure "$CLAUDE_OFFICIAL_MARKETPLACE" "$CLAUDE_OFFICIAL_SOURCE" || return 1
  claude_plugin_install "$CLAUDE_MATTPOCOCK_PLUGIN" || return 1
  claude_state_record mattpocock plugin "$(claude_plugin_field "$CLAUDE_MATTPOCOCK_PLUGIN" version)"
  claude_state_set mattpocock plugin "$CLAUDE_MATTPOCOCK_PLUGIN"
  local skills
  skills="$(claude_mattpocock_skills | paste -sd' ' || true)"
  [[ -n "$skills" ]] && info "skills: $skills"
  return 0
}

claude_mattpocock_update() {
  claude_exec "marketplace $CLAUDE_OFFICIAL_MARKETPLACE" \
    claude plugin marketplace update "$CLAUDE_OFFICIAL_MARKETPLACE" || return 1
  claude_exec "plugin $CLAUDE_MATTPOCOCK_PLUGIN" \
    claude plugin update "$CLAUDE_MATTPOCOCK_PLUGIN" --scope user || return 1
  claude_forget
  claude_state_set mattpocock version "$(claude_plugin_field "$CLAUDE_MATTPOCOCK_PLUGIN" version)"
}

claude_mattpocock_remove() { claude_plugin_remove "$CLAUDE_MATTPOCOCK_PLUGIN"; }
