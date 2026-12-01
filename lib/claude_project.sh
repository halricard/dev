#!/usr/bin/env bash
# Limpeza de um projeto que usou o antigo "dev agent" (dev claude clean).
#
# O dev agent gerava dentro do projeto a skill .claude/skills/dev, os
# subagentes .claude/agents/dev-*.md, o método TLC (.claude/skills/tlc-spec-driven),
# os servidores dev-playwright e dev-context7 no .mcp.json, um bloco no
# CLAUDE.md e permissões, modelo e esforço no .claude/settings.json. A parte de
# IA agora é global (dev claude install) e nada disso é mais usado.
#
# O clean tira só o que o dev agent gerou: arquivos com a marca
# "generated-by: dev agent", servidores MCP que chamam o comando dev, o bloco
# entre as marcas do CLAUDE.md e as regras exatas que ele gravava. A cópia do
# Impeccable no projeto (skill, subagentes e hooks) também sai, porque a skill
# global do dev a substitui; o contexto de design (.impeccable/, PRODUCT.md,
# DESIGN.md) e as especificações (.specs/) ficam. Antes, backup dos arquivos
# tocados em ~/.dev/claude/backups/<id>-clean-<projeto>.

CLAUDE_LEGACY_MARKER="generated-by: dev agent"
CLAUDE_LEGACY_BLOCK_BEGIN="<!-- >>> dev agent -->"
CLAUDE_LEGACY_BLOCK_END="<!-- <<< dev agent -->"

# Regras que o dev agent gravava no .claude/settings.json do projeto.
CLAUDE_LEGACY_ALLOW=(
  "Bash(dev gate *)" "Bash(dev lint *)" "Bash(dev test *)" "Bash(dev logs *)"
  "Bash(dev status *)" "Bash(dev snapshot *)" "Bash(dev snapshots *)"
  "Bash(dev schedule *)" "Bash(dev worker *)" "Bash(dev agent list *)"
)
CLAUDE_LEGACY_DENY=(
  "Bash(dev destroy *)" "Bash(dev db import *)" "Bash(dev passwd *)" "Bash(dev uninstall *)"
  "Bash(php *)" "Bash(composer *)" "Bash(mysql *)" "Bash(wp *)"
)

CLAUDE_CLEAN_IMPECCABLE=1

claude_json_list() { printf '%s\n' "$@" | jq -R . | jq -sc .; }

claude_has_marker() { [[ -f "$1" ]] && grep -q "$CLAUDE_LEGACY_MARKER" "$1"; }

# Servidores do .mcp.json que chamam o comando dev (o do PATH ou o do repositório).
claude_legacy_mcp_names() {
  local file="$PROJECT_DIR/.mcp.json"
  [[ -f "$file" ]] || return 0
  jq -r '.mcpServers // {} | to_entries[]
         | select((.value.command // "") | test("(^|/)dev$"))
         | .key' "$file" 2>/dev/null || true
}

claude_impeccable_project_hooks() {
  local file="$PROJECT_DIR/.claude/settings.local.json"
  [[ -f "$file" ]] || return 0
  jq -r '[.hooks // {} | .[] | .[]? | (.hooks // [])[] | .command // ""
          | select(contains("skills/impeccable/scripts/"))] | length' "$file" 2>/dev/null || true
}

claude_legacy_settings_rules() {
  local file="$PROJECT_DIR/.claude/settings.json"
  [[ -f "$file" ]] || return 0
  jq -r --argjson allow "$(claude_json_list "${CLAUDE_LEGACY_ALLOW[@]}")" \
        --argjson deny "$(claude_json_list "${CLAUDE_LEGACY_DENY[@]}")" '
    ([.permissions.allow // [] | .[] | select(. as $r | $allow | index($r))]
     + [.permissions.deny // [] | .[] | select(. as $r | $deny | index($r))]) | length' \
    "$file" 2>/dev/null || true
}

# Um item por linha: caminho relativo<TAB>descrição. O caminho é o que entra no backup.
claude_clean_items() {
  local file count name
  claude_has_marker "$PROJECT_DIR/.claude/skills/dev/SKILL.md" \
    && printf '.claude/skills/dev\tskill dev gerada pelo dev agent\n'
  [[ -d "$PROJECT_DIR/.claude/skills/tlc-spec-driven" ]] \
    && printf '.claude/skills/tlc-spec-driven\tmétodo TLC Spec-Driven\n'
  for file in "$PROJECT_DIR"/.claude/agents/*.md; do
    claude_has_marker "$file" || continue
    printf '.claude/agents/%s\tsubagente %s do dev agent\n' "$(basename "$file")" "$(basename "$file" .md)"
  done
  while IFS= read -r name; do
    [[ -n "$name" ]] && printf '.mcp.json\tservidor MCP %s (chamava o dev)\n' "$name"
  done < <(claude_legacy_mcp_names)
  if [[ -f "$PROJECT_DIR/.claude/settings.local.json" ]] \
     && jq -e '.enabledMcpjsonServers' "$PROJECT_DIR/.claude/settings.local.json" >/dev/null 2>&1; then
    printf '.claude/settings.local.json\tservidores do .mcp.json aprovados que não existem mais\n'
  fi
  if [[ -f "$PROJECT_DIR/CLAUDE.md" ]] && grep -qF "$CLAUDE_LEGACY_BLOCK_BEGIN" "$PROJECT_DIR/CLAUDE.md"; then
    printf 'CLAUDE.md\tbloco do dev agent no CLAUDE.md\n'
  fi
  count="$(claude_legacy_settings_rules)"
  if [[ -n "$count" ]] && (( count > 0 )); then
    printf '.claude/settings.json\t%s permissões gravadas pelo dev agent\n' "$count"
  fi
  if [[ -f "$PROJECT_DIR/.claude/settings.json" ]] \
     && jq -e '.model == "opus" or .effortLevel == "high"' "$PROJECT_DIR/.claude/settings.json" >/dev/null 2>&1; then
    printf '.claude/settings.json\tmodelo e esforço que o TLC fixava (opus, high)\n'
  fi
  if (( CLAUDE_CLEAN_IMPECCABLE )); then
    [[ -d "$PROJECT_DIR/.claude/skills/impeccable" ]] \
      && printf '.claude/skills/impeccable\tcópia do Impeccable no projeto (a global do dev a substitui)\n'
    for file in "$PROJECT_DIR"/.claude/agents/impeccable-*.md; do
      [[ -f "$file" ]] && printf '.claude/agents/%s\tsubagente do Impeccable no projeto\n' "$(basename "$file")"
    done
    count="$(claude_impeccable_project_hooks)"
    if [[ -n "$count" ]] && (( count > 0 )); then
      printf '.claude/settings.local.json\t%s hook(s) de design do Impeccable\n' "$count"
    fi
  fi
  return 0
}

claude_clean_cmd() {
  local args=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --keep-impeccable) CLAUDE_CLEAN_IMPECCABLE=0 ;;
      *)                 args+=("$1") ;;
    esac
    shift
  done
  claude_options "${args[@]}"
  has jq || die "falta o jq — instale com: sudo apt install jq"
  require_project

  step "LIMPEZA DO DEV AGENT  ${PROJECT_DIR/#$HOME/\~}"
  local items=()
  mapfile -t items < <(claude_clean_items)
  [[ -n "${items[0]:-}" ]] || items=()
  if (( ${#items[@]} == 0 )); then
    ok "nada do antigo dev agent neste projeto"
    claude_clean_next
    return 0
  fi
  local item path description
  for item in "${items[@]}"; do
    IFS=$'\t' read -r path description <<<"$item"
    printf '  %s•%s  %-46s %s\n' "$C_DIM" "$C_RESET" "$path" "$description"
  done
  blank
  info "fica: .specs/, .impeccable/, PRODUCT.md, DESIGN.md, o resto do CLAUDE.md e as suas configurações"
  (( CLAUDE_CLEAN_IMPECCABLE )) && hint "para manter a cópia do Impeccable no projeto: --keep-impeccable"
  if (( CLAUDE_PLAN )); then
    blank
    info "apenas simulação (--plan); nada foi modificado"
    return 0
  fi
  blank
  if (( ! CLAUDE_YES )); then
    [[ -t 0 ]] || die "a limpeza remove arquivos do projeto: sem terminal, só com --yes"
    confirm "limpar? (backup antes)" n || { info "nada foi modificado"; return 0; }
  fi
  claude_lock

  local paths=() id
  mapfile -t paths < <(printf '%s\n' "${items[@]}" | cut -f1 | sort -u)
  id="$(claude_project_backup "${paths[@]}")" || die "o backup falhou — nada foi removido"
  claude_clean_apply
  claude_log "clean $PROJECT_DIR (backup $id)"
  blank
  ok "projeto limpo"
  hint "para desfazer: $DEV claude restore $id"
  claude_clean_next
}

claude_clean_apply() {
  local file name names=()
  if claude_has_marker "$PROJECT_DIR/.claude/skills/dev/SKILL.md"; then
    rm -rf "$PROJECT_DIR/.claude/skills/dev"
  fi
  rm -rf "$PROJECT_DIR/.claude/skills/tlc-spec-driven"
  for file in "$PROJECT_DIR"/.claude/agents/*.md; do
    claude_has_marker "$file" && rm -f "$file"
  done
  ok "skill dev, TLC e subagentes do dev agent removidos"

  mapfile -t names < <(claude_legacy_mcp_names)
  if [[ -n "${names[0]:-}" ]]; then
    json_edit "$PROJECT_DIR/.mcp.json" '.mcpServers |= with_entries(select(.key as $k | $names | index($k) | not))' \
      --argjson names "$(claude_json_list "${names[@]}")" || return 1
    claude_json_drop_if_empty "$PROJECT_DIR/.mcp.json" '(.mcpServers // {}) == {} and (del(.mcpServers) == {})'
    ok ".mcp.json sem os servidores do dev agent"
  fi

  local local_settings="$PROJECT_DIR/.claude/settings.local.json"
  if [[ -f "$local_settings" ]]; then
    local remaining='[]'
    [[ -f "$PROJECT_DIR/.mcp.json" ]] && remaining="$(jq -c '.mcpServers // {} | keys' "$PROJECT_DIR/.mcp.json" 2>/dev/null || echo '[]')"
    json_edit "$local_settings" '
      if .enabledMcpjsonServers then
        .enabledMcpjsonServers |= map(select(. as $n | $remaining | index($n)))
        | if .enabledMcpjsonServers == [] then del(.enabledMcpjsonServers) else . end
      else . end' --argjson remaining "$remaining" || return 1
    if (( CLAUDE_CLEAN_IMPECCABLE )); then
      json_edit "$local_settings" '
        if .hooks then
          .hooks |= (with_entries(.value |= [ .[]? | .hooks = [ (.hooks // [])[]
                       | select((.command // "") | contains("skills/impeccable/scripts/") | not) ]
                     | select(.hooks | length > 0) ])
                   | with_entries(select(.value | length > 0)))
          | if .hooks == {} then del(.hooks) else . end
          | if (.hooks == null and (.description // "" | startswith("Impeccable"))) then del(.description) else . end
        else . end' || return 1
    fi
    claude_json_drop_if_empty "$local_settings" '. == {}'
  fi

  if [[ -f "$PROJECT_DIR/CLAUDE.md" ]] && grep -qF "$CLAUDE_LEGACY_BLOCK_BEGIN" "$PROJECT_DIR/CLAUDE.md"; then
    local tmp
    tmp="$(mktemp -p "$DEV_TMP")"
    awk -v begin="$CLAUDE_LEGACY_BLOCK_BEGIN" -v end="$CLAUDE_LEGACY_BLOCK_END" '
      $0 == begin { skip = 1; next }
      $0 == end   { skip = 0; next }
      !skip' "$PROJECT_DIR/CLAUDE.md" > "$tmp"
    if grep -q '[^[:space:]]' "$tmp"; then
      cat "$tmp" > "$PROJECT_DIR/CLAUDE.md"
      ok "bloco do dev agent tirado do CLAUDE.md"
    else
      rm -f "$PROJECT_DIR/CLAUDE.md"
      ok "CLAUDE.md removido (só tinha o bloco do dev agent)"
    fi
  fi

  local settings="$PROJECT_DIR/.claude/settings.json"
  if [[ -f "$settings" ]]; then
    json_edit "$settings" '
      if .permissions then
        .permissions.allow |= ((. // []) | map(select(. as $r | $allow | index($r) | not)))
        | .permissions.deny |= ((. // []) | map(select(. as $r | $deny | index($r) | not)))
        | if .permissions.allow == [] then del(.permissions.allow) else . end
        | if .permissions.deny == [] then del(.permissions.deny) else . end
        | if .permissions == {} then del(.permissions) else . end
      else . end
      | if .model == "opus" then del(.model) else . end
      | if .effortLevel == "high" then del(.effortLevel) else . end' \
      --argjson allow "$(claude_json_list "${CLAUDE_LEGACY_ALLOW[@]}")" \
      --argjson deny "$(claude_json_list "${CLAUDE_LEGACY_DENY[@]}")" || return 1
    claude_json_drop_if_empty "$settings" '. == {}'
    ok ".claude/settings.json sem as permissões, o modelo e o esforço do dev agent"
  fi

  if (( CLAUDE_CLEAN_IMPECCABLE )); then
    rm -rf "$PROJECT_DIR/.claude/skills/impeccable"
    rm -f "$PROJECT_DIR"/.claude/agents/impeccable-*.md
    ok "cópia do Impeccable no projeto removida (.impeccable/ e PRODUCT.md ficam)"
  fi

  rmdir "$PROJECT_DIR/.claude/agents" "$PROJECT_DIR/.claude/skills" 2>/dev/null || true
  rmdir "$PROJECT_DIR/.claude" 2>/dev/null || true
  return 0
}

claude_json_drop_if_empty() {
  local file="$1" test="$2"
  [[ -f "$file" ]] || return 0
  jq -e "$test" "$file" >/dev/null 2>&1 && rm -f "$file"
  return 0
}

claude_clean_next() {
  blank
  info "o projeto não precisa de arquivos do dev para a IA: as ferramentas são globais"
  hint "se ainda não instalou: $DEV claude install"
  hint "opcional, neste projeto, no Claude Code: /setup-matt-pocock-skills (rastreador de issues)"
  [[ -f "$PROJECT_DIR/PRODUCT.md" ]] || hint "opcional, se o projeto tem UI: /impeccable init"
  blank
}

# Backup dos caminhos do projeto que o clean toca, no mesmo formato dos outros
# backups (MANIFEST com sha256), com a linha project= que o restore reconhece.
claude_project_backup() {
  local root id dir path present=()
  root="$(claude_backup_root)"
  if ! mkdir -p "$root" 2>/dev/null || [[ ! -d "$root" ]]; then
    bad "não consegui criar $root"
    return 1
  fi
  chmod 700 "$DEV_CLAUDE" "$root" || return 1
  id="$(date +%Y%m%d-%H%M%S)-clean-${PROJECT_NAME:-$(basename "$PROJECT_DIR")}"
  dir="$root/$id"
  for path in "$@"; do
    [[ -e "$PROJECT_DIR/$path" ]] && present+=("$path")
  done
  if ! (
    umask 077
    mkdir -p "$dir/files/project" || exit 1
    if (( ${#present[@]} )); then
      tar -C "$PROJECT_DIR" -cf - "${present[@]}" | tar -C "$dir/files/project" -xf - || exit 1
    fi
    exit 0
  ); then
    rm -rf "$dir"
    bad "não consegui copiar os arquivos do projeto para $dir"
    return 1
  fi
  chmod -R go-rwx "$dir"
  {
    printf 'id=%s\n' "$id"
    printf 'reason=clean\n'
    printf 'date=%s\n' "$(date '+%F %T %z')"
    printf 'project=%s\n' "$PROJECT_DIR"
    printf 'sizes:\n'
    (cd "$dir" && find files -type f -printf '%s  %p\n' | sort -k2) || true
    printf 'files:\n'
    (cd "$dir" && find files -type f -print0 | sort -z | xargs -0 -r sha256sum) || true
  } > "$dir/MANIFEST"
  chmod 600 "$dir/MANIFEST"
  ok "backup  ${dir/#$HOME/\~}" >&2
  printf '%s\n' "$id"
}

# Restauração de um backup do clean: devolve os arquivos ao projeto.
claude_project_restore() {
  local dir="$1" id project
  id="$(basename "$dir")"
  project="$(sed -n 's/^project=//p' "$dir/MANIFEST" || true)"
  [[ -d "$project" ]] || die "o projeto $project não existe mais"
  step "RESTAURAR $id"
  label "projeto" "${project/#$HOME/\~}"
  claude_backup_valid "$dir" || die "o backup $id não confere com o MANIFEST — não restauro um backup corrompido"
  (cd "$dir/files/project" && find . -mindepth 1 -maxdepth 3 -type f | sed 's|^\./||' | sort) \
    | while IFS= read -r path; do info "$path"; done || true
  if (( CLAUDE_PLAN )); then
    blank
    info "apenas simulação (--plan); nada foi modificado"
    return 0
  fi
  blank
  claude_confirm "devolver esses arquivos ao projeto?" || { info "nada foi modificado"; return 0; }
  claude_lock
  cp -a "$dir/files/project/." "$project/"
  claude_log "restore $id em $project"
  ok "arquivos do backup $id devolvidos a ${project/#$HOME/\~}"
  blank
}
