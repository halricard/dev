#!/usr/bin/env bash
# Caveman só com as skills de voz (caveman, ultracave e megacave), pelo
# instalador de skills que o README do projeto indica (npx skills add), fixado
# na tag da release e restrito ao Claude Code. O instalador completo do
# Caveman, o plugin, o MCP caveman-shrink, a statusline e os hooks ficam de
# fora: nada roda em segundo plano.

claude_caveman_title() { printf 'CAVEMAN\n'; }

claude_caveman_skills() { tr ' ' '\n' <<<"$CAVEMAN_SKILLS" | grep . || true; }

# Rastros do instalador completo: hook, MCP ou plugin do Caveman.
claude_caveman_extras() {
  claude_hook_commands | grep -i caveman | sed 's/^/hook: /' || true
  claude_mcp_names | grep -i caveman | sed 's/^/servidor MCP: /' || true
  claude_user_plugins | grep -i '^caveman@' | sed 's/^/plugin: /' || true
}

claude_caveman_check() {
  local skill missing=0 extras
  while IFS= read -r skill; do
    claude_skill_present "$skill" || missing=$(( missing + 1 ))
  done < <(claude_caveman_skills)
  extras="$(claude_caveman_extras | head -1 || true)"
  if (( missing )); then
    CHECK_STATE="missing"
    [[ -n "$extras" ]] && CHECK_DETAIL="só o instalador completo ($extras)"
    return 0
  fi
  CHECK_STATE="ok"
  CHECK_DETAIL="skills $CAVEMAN_SKILLS ($CAVEMAN_VERSION), sem hook nem MCP"
  CHECK_HINT="ative com /caveman; desative dizendo: stop caveman"
  if [[ -n "$extras" ]]; then
    CHECK_STATE="warn"
    CHECK_DETAIL="skills presentes, mas também $extras"
    CHECK_HINT="o dev usa só as skills; tire o resto com: $DEV claude reset"
  elif ! claude_recorded caveman; then
    CHECK_STATE="warn"
    CHECK_DETAIL="skills instaladas fora do dev"
    CHECK_HINT="o install as substitui pelas de $CAVEMAN_VERSION"
  elif [[ "$(claude_state_get caveman version)" != "$CAVEMAN_VERSION" ]]; then
    CHECK_STATE="outdated"
    CHECK_DETAIL="skills de $(claude_state_get caveman version) (o dev fixa $CAVEMAN_VERSION)"
  fi
}

claude_caveman_plan() {
  info "caveman: skills $CAVEMAN_SKILLS de JuliusBrussee/caveman@$CAVEMAN_VERSION, só para o Claude Code"
}

claude_caveman_install() {
  local skills=() skill
  mapfile -t skills < <(claude_caveman_skills)
  for skill in "${skills[@]}"; do
    rm -rf "$(claude_skill_dir "$skill")"
  done
  claude_exec "caveman $CAVEMAN_VERSION (só skills)" claude_npx "skills@$SKILLS_CLI_VERSION" add \
    "JuliusBrussee/caveman@$CAVEMAN_VERSION" --skill "${skills[@]}" \
    -g -a claude-code --copy -y || return 1
  for skill in "${skills[@]}"; do
    claude_skill_present "$skill" || { bad "a skill $skill não chegou em ~/.claude/skills"; return 1; }
  done
  claude_state_record caveman skills "$CAVEMAN_VERSION"
  claude_state_set caveman skills "$CAVEMAN_SKILLS"
}

claude_caveman_update() { claude_caveman_install; }

claude_caveman_remove() {
  local skill
  while IFS= read -r skill; do
    rm -rf "$(claude_skill_dir "$skill")"
  done < <(claude_caveman_skills)
  ok "skills do Caveman removidas"
}
