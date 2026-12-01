#!/usr/bin/env bash
# Caveman sempre ligado, sem o plugin completo. Entram só as skills de voz
# (caveman, ultracave e megacave), pelo instalador de skills que o README do
# projeto indica (npx skills add), fixadas na tag da release e restritas ao
# Claude Code, e dois hooks do dev no ~/.claude/settings.json:
#
#   SessionStart    imprime as regras da skill caveman, que entram no contexto
#                   em toda sessão nova, retomada, depois do /clear e da compactação
#   SubagentStart   entrega as mesmas regras a cada subagente (additionalContext)
#
# Os dois chamam ~/.dev/claude/bin/caveman-hook, gerado pelo dev. O plugin
# completo do Caveman faz o mesmo, mas traz 23 skills, 3 subagentes e reforço a
# cada prompt, cerca do dobro de contexto por sessão; uma instalação dele é
# trocada por esta, com os arquivos que ele grava em ~/.claude.

CLAUDE_CAVEMAN_PLUGIN="caveman@caveman"
CLAUDE_CAVEMAN_MARKETPLACE="caveman"

claude_caveman_title() { printf 'CAVEMAN\n'; }

claude_caveman_skills() { tr ' ' '\n' <<<"$CAVEMAN_SKILLS" | grep . || true; }

claude_caveman_hook_script() { printf '%s\n' "$DEV_CLAUDE/bin/caveman-hook"; }

# Comando de cada hook, exatamente como fica no settings.json.
claude_caveman_hook_command() {
  local kind="session"
  [[ "$1" == SubagentStart ]] && kind="subagent"
  printf '"%s" %s\n' "$(claude_caveman_hook_script)" "$kind"
}

claude_caveman_hook_registered() {
  local event="$1" command
  command="$(claude_caveman_hook_command "$event")"
  [[ -f "$CLAUDE_SETTINGS" ]] || return 1
  jq -e --arg e "$event" --arg c "$command" \
    'any(.hooks[$e][]?; any(.hooks[]?; .command == $c))' "$CLAUDE_SETTINGS" >/dev/null 2>&1
}

claude_caveman_plugin_present() { claude_plugin_installed "$CLAUDE_CAVEMAN_PLUGIN"; }

claude_caveman_check() {
  local skill missing=0 hooks=0
  while IFS= read -r skill; do
    claude_skill_present "$skill" || missing=$(( missing + 1 ))
  done < <(claude_caveman_skills)
  claude_caveman_hook_registered SessionStart && hooks=$(( hooks + 1 ))
  claude_caveman_hook_registered SubagentStart && hooks=$(( hooks + 1 ))
  [[ -x "$(claude_caveman_hook_script)" ]] || hooks=0

  if claude_caveman_plugin_present; then
    CHECK_STATE="outdated"
    CHECK_DETAIL="plugin completo do Caveman (23 skills, 3 subagentes)"
    claude_recorded caveman || CHECK_STATE="missing"
    return 0
  fi
  if (( missing )) && ! claude_recorded caveman; then
    CHECK_STATE="missing"
    return 0
  fi
  if (( missing || hooks < 2 )); then
    CHECK_STATE="outdated"
    CHECK_DETAIL="skills sem os hooks que ligam o modo em toda sessão"
    (( missing )) && { CHECK_STATE="broken"; CHECK_DETAIL="faltam skills do Caveman"; }
    return 0
  fi
  CHECK_STATE="ok"
  CHECK_DETAIL="skills $CAVEMAN_SKILLS ($CAVEMAN_VERSION), ligado em toda sessão e subagente"
  CHECK_HINT="desligar numa sessão: stop caveman; modos mais fortes: /caveman ultra, /caveman wenyan"
  if [[ "$(claude_state_get caveman version)" != "$CAVEMAN_VERSION" ]]; then
    CHECK_STATE="outdated"
    CHECK_DETAIL="skills de $(claude_state_get caveman version) (o dev fixa $CAVEMAN_VERSION)"
  fi
  return 0
}

claude_caveman_plan() {
  claude_caveman_plugin_present \
    && info "caveman: tira o plugin completo (23 skills, 3 subagentes, hooks dele e estado em ~/.claude)"
  info "caveman: skills $CAVEMAN_SKILLS de JuliusBrussee/caveman@$CAVEMAN_VERSION, só para o Claude Code"
  info "caveman: hooks SessionStart e SubagentStart do dev, que ligam o modo em toda sessão e subagente"
}

# Tira o plugin completo e o que ele grava em ~/.claude.
claude_caveman_remove_plugin() {
  if claude_caveman_plugin_present; then
    claude_plugin_remove "$CLAUDE_CAVEMAN_PLUGIN" || return 1
  fi
  if line_in "$CLAUDE_CAVEMAN_MARKETPLACE" < <(claude_marketplace_names); then
    claude_exec "remover o marketplace $CLAUDE_CAVEMAN_MARKETPLACE" \
      claude plugin marketplace remove "$CLAUDE_CAVEMAN_MARKETPLACE" || return 1
    claude_forget
  fi
  rm -f "$CLAUDE_HOME/hooks/caveman-statusline.sh" "$CLAUDE_HOME/hooks/caveman-statusline.ps1"
  rmdir "$CLAUDE_HOME/hooks" 2>/dev/null || true
  rm -rf "$CLAUDE_HOME"/.caveman-*
  if [[ -f "$CLAUDE_SETTINGS" ]] \
     && jq -e '(.statusLine.command // "") | contains("caveman-statusline")' "$CLAUDE_SETTINGS" >/dev/null 2>&1; then
    json_edit "$CLAUDE_SETTINGS" 'del(.statusLine)' || return 1
  fi
  return 0
}

claude_caveman_write_script() {
  local script
  script="$(claude_caveman_hook_script)"
  mkdir -p "$(dirname "$script")"
  cat > "$script" <<SH
#!/usr/bin/env bash
# Gerado pelo dev claude. Liga o modo caveman: "session" imprime as regras da
# skill caveman para o SessionStart; "subagent" as entrega em JSON para o
# SubagentStart. Sem a skill, não imprime nada.
skill="$(claude_skill_dir caveman)/SKILL.md"
[[ -f "\$skill" ]] || exit 0
text="CAVEMAN MODE ACTIVE — mode: caveman
\$(awk 'NR == 1 && /^---\$/ { head = 1; next } head && /^---\$/ { head = 0; next } !head' "\$skill")"
case "\${1:-session}" in
  subagent) jq -n --arg text "\$text" '{hookSpecificOutput: {hookEventName: "SubagentStart", additionalContext: \$text}}' ;;
  *)        printf '%s\n' "\$text" ;;
esac
SH
  chmod +x "$script"
}

claude_caveman_register_hooks() {
  local event command
  for event in SessionStart SubagentStart; do
    claude_caveman_hook_registered "$event" && continue
    command="$(claude_caveman_hook_command "$event")"
    [[ -f "$CLAUDE_SETTINGS" ]] || { mkdir -p "$CLAUDE_HOME"; printf '{}\n' > "$CLAUDE_SETTINGS"; }
    json_edit "$CLAUDE_SETTINGS" \
      '.hooks[$e] = ((.hooks[$e] // []) + [{hooks: [{type: "command", command: $c}]}])' \
      --arg e "$event" --arg c "$command" || return 1
  done
  ok "hooks SessionStart e SubagentStart do caveman"
}

claude_caveman_unregister_hooks() {
  [[ -f "$CLAUDE_SETTINGS" ]] || return 0
  json_edit "$CLAUDE_SETTINGS" '
    if .hooks then
      .hooks |= (with_entries(.value |= [ .[]? | .hooks = [ (.hooks // [])[]
                   | select((.command // "") as $c | ($c == $session or $c == $subagent) | not) ]
                 | select(.hooks | length > 0) ])
               | with_entries(select(.value | length > 0)))
      | if .hooks == {} then del(.hooks) else . end
    else . end' \
    --arg session "$(claude_caveman_hook_command SessionStart)" \
    --arg subagent "$(claude_caveman_hook_command SubagentStart)"
}

claude_caveman_install() {
  claude_caveman_remove_plugin || return 1
  local skills=() skill
  mapfile -t skills < <(claude_caveman_skills)
  for skill in "${skills[@]}"; do
    rm -rf "$(claude_skill_dir "$skill")"
  done
  claude_exec "caveman $CAVEMAN_VERSION (skills de voz)" claude_npx "skills@$SKILLS_CLI_VERSION" add \
    "JuliusBrussee/caveman@$CAVEMAN_VERSION" --skill "${skills[@]}" \
    -g -a claude-code --copy -y || return 1
  for skill in "${skills[@]}"; do
    claude_skill_present "$skill" || { bad "a skill $skill não chegou em ~/.claude/skills"; return 1; }
  done
  claude_caveman_write_script
  claude_caveman_register_hooks || return 1
  claude_state_clear caveman
  claude_state_record caveman skills "$CAVEMAN_VERSION"
  claude_state_set caveman skills "$CAVEMAN_SKILLS"
}

claude_caveman_update() { claude_caveman_install; }

claude_caveman_remove() {
  local skill
  claude_caveman_unregister_hooks || return 1
  rm -f "$(claude_caveman_hook_script)"
  while IFS= read -r skill; do
    rm -rf "$(claude_skill_dir "$skill")"
  done < <(claude_caveman_skills)
  claude_caveman_remove_plugin || return 1
  ok "Caveman removido: skills e hooks"
}
