#!/usr/bin/env bash
# Skill de UI do Impeccable, pelo instalador oficial na versão fixada, no
# escopo do usuário (~/.claude/skills/impeccable) e sem o hook de design: o
# hook rodaria a cada edição, em qualquer arquivo, e baixaria o motor na
# primeira. O instalador também põe os subagentes do Impeccable em
# ~/.claude/agents (impeccable-*.md), que o dev registra como seus. O motor fica
# no cache do próprio Impeccable (~/.impeccable).

claude_impeccable_title() { printf 'IMPECCABLE\n'; }

claude_impeccable_version() {
  local file
  file="$(claude_skill_dir impeccable)/SKILL.md"
  [[ -f "$file" ]] || return 0
  sed -n 's/^version:[[:space:]]*//p' "$file" | head -1 | tr -d "\"' " || true
}

claude_impeccable_agents() {
  local file
  for file in "$CLAUDE_HOME"/agents/impeccable-*.md; do
    [[ -f "$file" ]] && basename "$file"
  done
  return 0
}

claude_impeccable_hooked() {
  local command
  while IFS= read -r command; do
    [[ "$command" == *skills/impeccable/scripts/* ]] && return 0
  done < <(claude_hook_commands)
  return 1
}

claude_impeccable_check() {
  if ! claude_skill_present impeccable; then
    CHECK_STATE="missing"
    return 0
  fi
  local version
  version="$(claude_impeccable_version)"
  CHECK_STATE="ok"
  CHECK_DETAIL="skill ${version:-sem versão}, sem hook"
  CHECK_HINT="em cada projeto de UI: /impeccable init"
  if ! claude_recorded impeccable; then
    CHECK_STATE="warn"
    CHECK_DETAIL="skill ${version:-sem versão} instalada fora do dev"
    CHECK_HINT="o install a substitui pela $IMPECCABLE_VERSION (pede confirmação)"
    return 0
  fi
  if [[ "$version" != "$IMPECCABLE_VERSION" ]]; then
    CHECK_STATE="outdated"
    CHECK_DETAIL="skill ${version:-sem versão} (o dev fixa a $IMPECCABLE_VERSION)"
  fi
  if claude_impeccable_hooked; then
    CHECK_STATE="warn"
    CHECK_DETAIL="skill ${version:-sem versão} com o hook de design ativo"
    CHECK_HINT="o dev instala sem hook; tire com: $DEV claude reset --only hooks"
  fi
}

claude_impeccable_plan() {
  info "impeccable: impeccable@$IMPECCABLE_VERSION install --providers=claude --scope=user --no-hooks"
}

claude_impeccable_install() {
  local force=()
  if claude_skill_present impeccable; then
    if ! claude_recorded impeccable; then
      warn "já existe uma skill impeccable em ~/.claude/skills que não veio do dev"
      claude_confirm "substituir pela versão $IMPECCABLE_VERSION?" || { info "skill mantida"; return 1; }
    fi
    force=(--force)
  fi
  claude_exec "impeccable $IMPECCABLE_VERSION" claude_npx "impeccable@$IMPECCABLE_VERSION" install \
    -y --providers=claude --scope=user --no-hooks "${force[@]}" || return 1
  claude_skill_present impeccable || { bad "o instalador terminou sem a skill em ~/.claude/skills/impeccable"; return 1; }
  claude_state_record impeccable npx "$IMPECCABLE_VERSION"
  claude_state_set impeccable skills impeccable
  claude_state_set impeccable agents "$(claude_impeccable_agents | paste -sd' ' || true)"
}

claude_impeccable_update() { claude_impeccable_install; }

claude_impeccable_remove() {
  local agent
  while IFS= read -r agent; do
    [[ -n "$agent" ]] && rm -f "$CLAUDE_HOME/agents/$agent"
  done < <(claude_state_get impeccable agents | tr ' ' '\n')
  rm -rf "$(claude_skill_dir impeccable)"
  ok "skill impeccable e subagentes removidos"
  hint "o cache do motor fica em ~/.impeccable; apague-o à mão se quiser"
}
