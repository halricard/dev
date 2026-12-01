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
#
# O clean --all leva o projeto ao zero, como se nunca tivesse sido usado com IA:
# saem também .claude/ inteiro (com os worktrees de subagentes), .mcp.json,
# CLAUDE.md, AGENTS.md, .specs/, .impeccable/, PRODUCT.md, DESIGN.md, os arquivos
# das skills do Matt Pocock (GLOSSARY.md, docs/agents/, docs/adr/, .scratch/), os
# blocos de IA do .gitignore e, fora do projeto, o que
# o Claude Code guarda dele: sessões e memória (~/.claude/projects/<pasta>), a
# entrada do projeto no ~/.claude.json e os prompts dele no history.jsonl. O
# código, docs/, os dados e o dev.conf ficam.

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
CLAUDE_CLEAN_ALL=0

# Arquivos de IA na raiz do projeto que o clean --all tira inteiros.
CLAUDE_CLEAN_ALL_PATHS=(.claude .mcp.json CLAUDE.md CLAUDE.local.md AGENTS.md .specs .impeccable PRODUCT.md DESIGN.md
                        GLOSSARY.md docs/agents docs/adr .scratch)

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

# ------------------------------------------------------------- clean --all
# O Claude Code guarda cada pasta em ~/.claude/projects com o caminho trocando
# todo caractere que não é letra ou número por "-".
claude_project_key() { printf '%s\n' "$1" | sed 's/[^A-Za-z0-9]/-/g'; }

# O projeto e as subpastas dele em que o Claude Code já abriu, pelo ~/.claude.json.
claude_project_paths() {
  printf '%s\n' "$PROJECT_DIR"
  [[ -f "$CLAUDE_JSON" ]] || return 0
  jq -r --arg p "$PROJECT_DIR" '.projects // {} | keys[] | select(startswith($p + "/"))' \
    "$CLAUDE_JSON" 2>/dev/null || true
}

claude_project_data_dirs() {
  local path key
  while IFS= read -r path; do
    key="$(claude_project_key "$path")"
    [[ -d "$CLAUDE_HOME/projects/$key" ]] && printf '%s\n' "$key"
  done < <(claude_project_paths | sort -u)
  return 0
}

claude_project_json_count() {
  [[ -f "$CLAUDE_JSON" ]] || { echo 0; return 0; }
  jq -r --arg p "$PROJECT_DIR" \
    '[.projects // {} | keys[] | select(. == $p or startswith($p + "/"))] | length' \
    "$CLAUDE_JSON" 2>/dev/null || echo 0
}

claude_project_history_count() {
  [[ -f "$CLAUDE_HOME/history.jsonl" ]] || { echo 0; return 0; }
  jq -c --arg p "$PROJECT_DIR" \
    'select((.project? // "") as $x | $x == $p or ($x | startswith($p + "/")))' \
    "$CLAUDE_HOME/history.jsonl" 2>/dev/null | wc -l || echo 0
}

# Blocos do .gitignore que começam com um comentário de IA (dev agent, Claude
# Code, Impeccable) e vão até a próxima linha em branco.
claude_gitignore_ai() {
  awk -v begin="$CLAUDE_GITIGNORE_BEGIN" -v end="$CLAUDE_GITIGNORE_END" '
    $0 == begin { block = 1; next }
    block && $0 == end { block = 0; next }
    block { next }
    /^#/ && /([Dd]ev agent|Claude Code|[Ii]mpeccable)/ { skip = 1 }
    skip && /^[[:space:]]*$/ { skip = 0; next }
    !skip' "$1"
}

claude_clean_all_items() {
  local path key
  for path in "${CLAUDE_CLEAN_ALL_PATHS[@]}"; do
    [[ -e "$PROJECT_DIR/$path" || -L "$PROJECT_DIR/$path" ]] || continue
    printf '%s\t%s\n' "$path" "$(claude_clean_all_label "$path")"
  done
  if [[ -f "$PROJECT_DIR/.gitignore" ]] \
     && ! cmp -s "$PROJECT_DIR/.gitignore" <(claude_gitignore_ai "$PROJECT_DIR/.gitignore"); then
    printf '.gitignore\tregras que o dev agent e o Impeccable acrescentaram\n'
  fi
  while IFS= read -r key; do
    # shellcheck disable=SC2088 # caminho mostrado ao usuário, não expandido
    printf '~/.claude/projects/%s\tsessões e memória deste projeto no Claude Code (%s)\n' "$key" \
      "$(du -sh "$CLAUDE_HOME/projects/$key" 2>/dev/null | cut -f1 || true)"
  done < <(claude_project_data_dirs)
  local count
  count="$(claude_project_json_count)"
  # shellcheck disable=SC2088 # caminho mostrado ao usuário, não expandido
  (( count > 0 )) && printf '~/.claude.json\tpermissões aprovadas, MCPs e confiança na pasta, só deste projeto\n'
  count="$(claude_project_history_count)"
  # shellcheck disable=SC2088 # caminho mostrado ao usuário, não expandido
  (( count > 0 )) && printf '~/.claude/history.jsonl\t%s prompt(s) deste projeto\n' "$count"
  return 0
}

claude_clean_all_label() {
  case "$1" in
    .claude)         printf 'configuração do Claude Code no projeto (skills, agentes, permissões)\n' ;;
    .mcp.json)       printf 'servidores MCP do projeto\n' ;;
    CLAUDE.md)       printf 'instruções do projeto para o Claude\n' ;;
    CLAUDE.local.md) printf 'instruções pessoais para o Claude\n' ;;
    .specs)          printf 'especificações do TLC\n' ;;
    .impeccable)     printf 'estado e contexto do Impeccable\n' ;;
    PRODUCT.md)      printf 'contexto de produto do Impeccable\n' ;;
    DESIGN.md)       printf 'contexto de design do Impeccable\n' ;;
    AGENTS.md)       printf 'instruções do projeto para agentes\n' ;;
    GLOSSARY.md)     printf 'glossário das skills do Matt Pocock\n' ;;
    docs/agents)     printf 'configuração das skills do Matt Pocock (issues, rótulos)\n' ;;
    docs/adr)        printf 'decisões (ADRs) das skills do Matt Pocock\n' ;;
    .scratch)        printf 'issues locais das skills do Matt Pocock\n' ;;
  esac
}

claude_clean_all_apply() {
  local path key
  for path in "${CLAUDE_CLEAN_ALL_PATHS[@]}"; do
    [[ -e "$PROJECT_DIR/$path" || -L "$PROJECT_DIR/$path" ]] || continue
    rm -rf "${PROJECT_DIR:?}/$path"
    ok "$path removido"
  done
  rmdir "$PROJECT_DIR/docs" 2>/dev/null || true
  if [[ -f "$PROJECT_DIR/.gitignore" ]]; then
    local tmp
    tmp="$(mktemp -p "$DEV_TMP")"
    claude_gitignore_ai "$PROJECT_DIR/.gitignore" > "$tmp"
    if ! cmp -s "$PROJECT_DIR/.gitignore" "$tmp"; then
      cat "$tmp" > "$PROJECT_DIR/.gitignore"
      ok ".gitignore sem as regras de IA"
    fi
  fi
  while IFS= read -r key; do
    rm -rf "${CLAUDE_HOME:?}/projects/$key"
    ok "sessões e memória de ~/.claude/projects/$key removidas"
  done < <(claude_project_data_dirs)
  if [[ -f "$CLAUDE_JSON" ]]; then
    json_edit "$CLAUDE_JSON" \
      'if .projects then .projects |= with_entries(select(.key != $p and (.key | startswith($p + "/") | not))) else . end' \
      --arg p "$PROJECT_DIR" || return 1
    ok "projeto tirado do ~/.claude.json"
  fi
  local history="$CLAUDE_HOME/history.jsonl"
  if [[ -f "$history" ]]; then
    local tmp
    tmp="$(mktemp "$history.XXXXXX")"
    if jq -c --arg p "$PROJECT_DIR" \
         'select((.project? // "") as $x | ($x == $p or ($x | startswith($p + "/"))) | not)' \
         "$history" > "$tmp"; then
      chmod --reference="$history" "$tmp" 2>/dev/null || true
      mv "$tmp" "$history"
      ok "prompts do projeto tirados do histórico"
    else
      rm -f "$tmp"
      warn "o history.jsonl não é JSON válido — ficou como estava"
    fi
  fi
  return 0
}

# Um item por linha: caminho relativo<TAB>descrição. O caminho é o que entra no backup.
claude_clean_items() {
  local file count name
  if (( CLAUDE_CLEAN_ALL )); then
    claude_clean_all_items
    return 0
  fi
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
      --all)             CLAUDE_CLEAN_ALL=1 ;;
      *)                 args+=("$1") ;;
    esac
    shift
  done
  claude_options "${args[@]}"
  has jq || die "falta o jq — instale com: sudo apt install jq"
  require_project

  if (( CLAUDE_CLEAN_ALL )); then
    step "PROJETO ${PROJECT_NAME:-$(basename "$PROJECT_DIR")} DO ZERO, SEM NADA DE IA  ${PROJECT_DIR/#$HOME/\~}"
    info "só este projeto: a configuração global do Claude Code e os outros projetos não mudam"
    blank
  else
    step "LIMPEZA DO DEV AGENT  ${PROJECT_DIR/#$HOME/\~}"
  fi
  local items=()
  mapfile -t items < <(claude_clean_items)
  [[ -n "${items[0]:-}" ]] || items=()
  if (( ${#items[@]} == 0 )); then
    if (( CLAUDE_CLEAN_ALL )); then
      ok "nada de IA neste projeto"
    else
      ok "nada do antigo dev agent neste projeto"
    fi
    claude_clean_next
    return 0
  fi
  local item path description
  for item in "${items[@]}"; do
    IFS=$'\t' read -r path description <<<"$item"
    printf '  %s•%s  %-46s %s\n' "$C_DIM" "$C_RESET" "$path" "$description"
  done
  blank
  if (( CLAUDE_CLEAN_ALL )); then
    info "fica: o código, docs/, os dados, o dev.conf e o resto do .gitignore"
    warn "feche as sessões do Claude Code abertas neste projeto antes de continuar"
  else
    info "fica: .specs/, .impeccable/, PRODUCT.md, DESIGN.md, o resto do CLAUDE.md e as suas configurações"
    (( CLAUDE_CLEAN_IMPECCABLE )) && hint "para manter a cópia do Impeccable no projeto: --keep-impeccable"
    hint "para levar o projeto ao zero, sem nada de IA: --all"
  fi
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
  mapfile -t paths < <(printf '%s\n' "${items[@]}" | cut -f1 | grep -v '^~' | sort -u || true)
  id="$(claude_project_backup "${paths[@]}")" || die "o backup falhou — nada foi removido"
  if (( CLAUDE_CLEAN_ALL )); then
    claude_clean_all_apply || die "a limpeza parou no meio — o backup $id tem tudo como estava"
  else
    claude_clean_apply
  fi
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
    if (( CLAUDE_CLEAN_ALL )); then
      local keys=() key
      mapfile -t keys < <(claude_project_data_dirs)
      mkdir -p "$dir/files/claude-projects" || exit 1
      for key in "${keys[@]}"; do
        [[ -n "$key" ]] || continue
        cp -a "$CLAUDE_HOME/projects/$key" "$dir/files/claude-projects/" || exit 1
      done
      if [[ -f "$CLAUDE_JSON" ]]; then
        jq --arg p "$PROJECT_DIR" \
          '{projects: (.projects // {} | with_entries(select(.key == $p or (.key | startswith($p + "/")))))}' \
          "$CLAUDE_JSON" > "$dir/files/claude-json-projects.json" || exit 1
      fi
      if [[ -f "$CLAUDE_HOME/history.jsonl" ]]; then
        jq -c --arg p "$PROJECT_DIR" \
          'select((.project? // "") as $x | $x == $p or ($x | startswith($p + "/")))' \
          "$CLAUDE_HOME/history.jsonl" > "$dir/files/history.jsonl" 2>/dev/null || true
      fi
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
  (cd "$dir/files/project" && find . -mindepth 1 -maxdepth 1 | sed 's|^\./||' | sort) \
    | while IFS= read -r path; do info "$path"; done || true
  [[ -d "$dir/files/claude-projects" ]] && info "sessões e memória do Claude Code deste projeto"
  [[ -f "$dir/files/claude-json-projects.json" ]] && info "entrada do projeto no ~/.claude.json"
  [[ -s "$dir/files/history.jsonl" ]] && info "prompts do projeto no histórico"
  if (( CLAUDE_PLAN )); then
    blank
    info "apenas simulação (--plan); nada foi modificado"
    return 0
  fi
  blank
  claude_confirm "devolver esses arquivos ao projeto?" || { info "nada foi modificado"; return 0; }
  claude_lock
  cp -a "$dir/files/project/." "$project/"
  if [[ -d "$dir/files/claude-projects" ]]; then
    mkdir -p "$CLAUDE_HOME/projects"
    cp -a "$dir/files/claude-projects/." "$CLAUDE_HOME/projects/"
  fi
  if [[ -f "$dir/files/claude-json-projects.json" && -f "$CLAUDE_JSON" ]]; then
    json_edit "$CLAUDE_JSON" '.projects = ((.projects // {}) + $saved[0].projects)' \
      --slurpfile saved "$dir/files/claude-json-projects.json" || die "não consegui devolver o projeto ao ~/.claude.json"
  fi
  if [[ -s "$dir/files/history.jsonl" ]]; then
    cat "$dir/files/history.jsonl" >> "$CLAUDE_HOME/history.jsonl"
  fi
  claude_log "restore $id em $project"
  ok "arquivos do backup $id devolvidos a ${project/#$HOME/\~}"
  blank
}

# ------------------------------------------------------------------ init
# "dev claude init" prepara um projeto para o Claude Code, em três passos que
# são entrevistas e por isso rodam dentro do próprio Claude Code, com o usuário:
#
#   /init                       CLAUDE.md do projeto
#   /impeccable init            contexto de produto e design (PRODUCT.md); só em
#                               projeto com telas
#
# Antes, o dev grava no .gitignore do projeto o bloco que diz o que desses
# arquivos vai para o git e o que fica local (claude_gitignore_block).
# O dev confere o que já foi feito pelos arquivos que cada passo grava, abre o
# Claude Code no projeto já com o comando do próximo passo e, quando o usuário
# sai, confere de novo. Fora o bloco do .gitignore, não grava nada no projeto. Quem diz
# que o projeto não tem telas fica registrado em ~/.dev/claude/projects.

CLAUDE_INIT_STEPS=(init impeccable)

# ------------------------------------------------------------- .gitignore
# O bloco do dev no .gitignore do projeto: o que o time versiona e o que fica
# na máquina de cada um, pelo que cada ferramenta recomenda. Os "!" liberam os
# arquivos nos projetos que ignoram tudo e liberam uma lista (como os do Moodle
# criados pelo dev); num .gitignore comum, não mudam nada. O resto do arquivo
# não é tocado.
CLAUDE_GITIGNORE_BEGIN="# >>> dev claude (Claude Code): o que vai para o git e o que fica local"
CLAUDE_GITIGNORE_END="# <<< dev claude"

claude_gitignore_block() {
  cat <<EOF
$CLAUDE_GITIGNORE_BEGIN
!/CLAUDE.md
!/.mcp.json
!/.specs/
!/PRODUCT.md
!/DESIGN.md
!/.claude/
!/.impeccable/
/CLAUDE.local.md
/.claude/settings.local.json
/.claude/worktrees/
**/.impeccable/config.local.json
**/.impeccable/hook.cache.json
**/.impeccable/hook.pending.json
**/.impeccable/*.png
**/.impeccable/review/
**/.impeccable/questions/
**/.impeccable/live/server.json
**/.impeccable/live/sessions/
**/.impeccable/live/previews/
**/.impeccable/live/annotations/
**/.impeccable/live/cache/
**/.impeccable/live/manual-edit-apply-transaction.json
**/.impeccable/live/manual-edit-events.jsonl
**/.impeccable/live/manual-edit-evidence/
**/.impeccable/live/pending-manual-edits.json
**/.impeccable/live/deferred-svelte-component-accepts.json
**/.impeccable/live/*.png
$CLAUDE_GITIGNORE_END
EOF
}

claude_gitignore_current() {
  local file="$PROJECT_DIR/.gitignore"
  [[ -f "$file" ]] || return 1
  [[ "$(awk -v begin="$CLAUDE_GITIGNORE_BEGIN" -v end="$CLAUDE_GITIGNORE_END" '
          $0 == begin { inside = 1 } inside { print } $0 == end { inside = 0 }' "$file")" \
     == "$(claude_gitignore_block)" ]]
}

# Grava o bloco no fim do .gitignore, trocando um anterior.
claude_gitignore_write() {
  local file="$PROJECT_DIR/.gitignore" rest="" tmp
  tmp="$(mktemp -p "$DEV_TMP")"
  if [[ -f "$file" ]]; then
    rest="$(awk -v begin="$CLAUDE_GITIGNORE_BEGIN" -v end="$CLAUDE_GITIGNORE_END" '
              $0 == begin { skip = 1; next }
              skip && $0 == end { skip = 0; next }
              !skip' "$file")"
  fi
  {
    if [[ -n "${rest//[[:space:]]/}" ]]; then
      printf '%s\n\n' "$rest"
    fi
    claude_gitignore_block
  } > "$tmp"
  mv "$tmp" "$file" || return 1
  ok ".gitignore com as regras de IA: CLAUDE.md, .specs/, PRODUCT.md e o .impeccable compartilhado vão para o git"
}
CLAUDE_INIT_IMPECCABLE=""

claude_init_command() {
  case "$1" in
    init)       printf '/init\n' ;;
    impeccable) printf '/impeccable init\n' ;;
  esac
}

claude_init_label() {
  case "$1" in
    init)       printf 'CLAUDE.md do projeto\n' ;;
    impeccable) printf 'contexto de produto e design (PRODUCT.md), para projetos com telas\n' ;;
  esac
}

claude_init_done() {
  case "$1" in
    init)       [[ -f "$PROJECT_DIR/CLAUDE.md" || -f "$PROJECT_DIR/AGENTS.md" ]] ;;
    impeccable) [[ -f "$PROJECT_DIR/PRODUCT.md" ]] ;;
  esac
}

claude_init_state_file() { printf '%s\n' "$DEV_CLAUDE/projects/$(claude_project_key "$PROJECT_DIR")"; }

claude_init_skipped() {
  [[ "$1" == impeccable ]] || return 1
  grep -qx 'impeccable=skip' "$(claude_init_state_file)" 2>/dev/null
}

claude_init_skip() {
  local file
  file="$(claude_init_state_file)"
  mkdir -p "$(dirname "$file")"
  printf 'impeccable=skip\n' > "$file"
}

claude_init_unskip() { rm -f "$(claude_init_state_file)"; }

claude_init_list() {
  local id mark
  if claude_gitignore_current; then mark="$(claude_mark ok)"; else mark="$(claude_mark missing)"; fi
  printf '  %s  %-28s %s\n' "$mark" ".gitignore" "o que vai para o git (CLAUDE.md, .specs, PRODUCT.md) e o que fica local"
  for id in "${CLAUDE_INIT_STEPS[@]}"; do
    if claude_init_done "$id"; then
      mark="$(claude_mark ok)"
    elif claude_init_skipped "$id"; then
      mark="${C_DIM}–${C_RESET}"
    else
      mark="$(claude_mark missing)"
    fi
    printf '  %s  %-28s %s%s\n' "$mark" "$(claude_init_command "$id")" "$(claude_init_label "$id")" \
      "$(claude_init_skipped "$id" && printf ' (pulado: sem telas)')"
  done
}

claude_init_pending() {
  local id
  for id in "${CLAUDE_INIT_STEPS[@]}"; do
    claude_init_done "$id" || claude_init_skipped "$id" || printf '%s\n' "$id"
  done
  return 0
}

claude_init_next_hints() {
  blank
}

claude_init_cmd() {
  local args=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --no-impeccable) CLAUDE_INIT_IMPECCABLE="skip" ;;
      --impeccable)    CLAUDE_INIT_IMPECCABLE="ask" ;;
      *)               args+=("$1") ;;
    esac
    shift
  done
  claude_options "${args[@]}"
  require_project
  claude_require
  if ! claude_skill_present impeccable; then
    bad "faltam as ferramentas globais do Claude Code"
    hint "rode antes, uma vez por máquina: $DEV claude install"
    exit 1
  fi
  if (( ! CLAUDE_PLAN )); then
    case "$CLAUDE_INIT_IMPECCABLE" in
      skip) claude_init_skip ;;
      ask)  claude_init_unskip ;;
    esac
  fi

  step "PROJETO ${PROJECT_NAME:-$(basename "$PROJECT_DIR")} NO CLAUDE CODE  ${PROJECT_DIR/#$HOME/\~}"
  if (( ! CLAUDE_PLAN )) && ! claude_gitignore_current; then
    claude_gitignore_write || die "não consegui gravar o .gitignore"
  fi
  claude_init_list
  blank
  local pending=()
  mapfile -t pending < <(claude_init_pending)
  [[ -n "${pending[0]:-}" ]] || pending=()
  if (( ${#pending[@]} == 0 )); then
    if claude_gitignore_current; then
      ok "projeto pronto"
    else
      info "falta só o bloco do .gitignore (apenas mostra, --plan); rode: $DEV claude init"
    fi
    claude_init_next_hints
    return 0
  fi
  info "cada passo é uma entrevista no Claude Code: você responde e ele grava os arquivos no projeto"
  if (( CLAUDE_PLAN )); then
    info "apenas mostra (--plan); nada foi aberto"
    blank
    return 0
  fi
  if [[ ! -t 0 || ! -t 1 ]]; then
    hint "num terminal, o dev abre o Claude Code em cada passo; ou digite no Claude Code, nesta ordem:"
    local id
    for id in "${pending[@]}"; do hint "  $(claude_init_command "$id")"; done
    blank
    return 0
  fi

  local id command
  for id in "${pending[@]}"; do
    command="$(claude_init_command "$id")"
    if [[ "$id" == impeccable ]]; then
      if ! confirm "o projeto tem telas (site, painel, app)? o /impeccable init só serve para elas" s; then
        claude_init_skip
        info "/impeccable init pulado; para fazer depois: $DEV claude init --impeccable"
        continue
      fi
    fi
    step "PASSO  $command"
    info "$(claude_init_label "$id")"
    hint "o Claude Code abre já com $command; responda às perguntas e, no fim, saia com /exit"
    hint "na primeira vez nesta pasta, ele pergunta se você confia nela: escolha Yes"
    confirm "abrir o Claude Code agora?" s || { info "parado; rode $DEV claude init quando quiser continuar"; blank; return 0; }
    (cd "$PROJECT_DIR" && claude "$command") || true
    if claude_init_done "$id"; then
      ok "$command concluído"
    else
      warn "$command não terminou — rode $DEV claude init para retomar deste passo"
      blank
      return 1
    fi
  done
  blank
  ok "projeto pronto"
  hint "commite os arquivos que os passos criaram (git status mostra quais)"
  claude_init_next_hints
}
