#!/usr/bin/env bash
# Backup, restauração e reset do Claude Code (dev claude backup, restore, reset).
#
# O backup copia para ~/.dev/claude/backups/<id> o que o dev pode mudar no
# ~/.claude, mais os servidores MCP do usuário (só a chave mcpServers do
# ~/.claude.json) e o estado do dev. Login (.credentials.json), sessões,
# histórico e projetos não entram porque nada aqui os toca. Diretório 0700,
# arquivos só do usuário, e um MANIFEST com sha256 e tamanho de cada arquivo.
#
# O reset tira o que veio de outras instalações: plugins e marketplaces de
# terceiros, servidores MCP do usuário, skills, comandos, agentes, hooks,
# statusline e as instruções globais (CLAUDE.md). Fica o que o dev instalou e
# tudo o que o dev não reconhece. Sempre com backup antes; sem backup, nada sai.

CLAUDE_BACKUP_ITEMS=(
  settings.json settings.local.json CLAUDE.md RTK.md
  plugins/installed_plugins.json plugins/known_marketplaces.json
  skills commands agents hooks
)

# Tipos de item do reset, na ordem em que saem: os plugins antes dos
# marketplaces de onde vieram.
CLAUDE_RESET_KINDS=(plugins mcp skills commands agents hooks statusline instructions)
CLAUDE_RESET_ONLY=()

claude_backup_root() { printf '%s\n' "$DEV_CLAUDE/backups"; }

# Cria um backup e imprime o id. As mensagens vão para a saída de erro.
claude_backup_create() {
  local reason="$1" root id dir n=2 item present=() needed free
  root="$(claude_backup_root)"
  if ! mkdir -p "$root" 2>/dev/null || [[ ! -d "$root" ]]; then
    bad "não consegui criar $root"
    return 1
  fi
  chmod 700 "$DEV_CLAUDE" "$root" || return 1
  id="$(date +%Y%m%d-%H%M%S)-$reason"
  while [[ -e "$root/$id" ]]; do
    id="$(date +%Y%m%d-%H%M%S)-$reason-$n"
    n=$(( n + 1 ))
  done
  dir="$root/$id"

  for item in "${CLAUDE_BACKUP_ITEMS[@]}"; do
    [[ -e "$CLAUDE_HOME/$item" || -L "$CLAUDE_HOME/$item" ]] && present+=("$item")
  done

  needed=0
  if (( ${#present[@]} )); then
    needed="$( (cd "$CLAUDE_HOME" && du -sck "${present[@]}" 2>/dev/null) | tail -1 | cut -f1 || true)"
  fi
  free="$(df -Pk "$root" 2>/dev/null | awk 'NR==2 {print $4}' || true)"
  if [[ -n "$free" && -n "$needed" ]] && (( needed + 1024 > free )); then
    bad "sem espaço para o backup em $root: precisa de ${needed} KB, há ${free} KB"
    return 1
  fi

  if ! (
    umask 077
    mkdir -p "$dir/files/claude" "$dir/files/state" || exit 1
    if (( ${#present[@]} )); then
      tar -C "$CLAUDE_HOME" -cf - "${present[@]}" | tar -C "$dir/files/claude" -xf - || exit 1
    fi
    if [[ -f "$CLAUDE_JSON" ]]; then
      jq '{mcpServers: (.mcpServers // {})}' "$CLAUDE_JSON" > "$dir/files/mcp.json" || exit 1
    fi
    if [[ -d "$DEV_CLAUDE/state" ]]; then
      cp -a "$DEV_CLAUDE/state/." "$dir/files/state/" || exit 1
    fi
    exit 0
  ) >&2; then
    rm -rf "$dir"
    bad "não consegui copiar as configurações para $dir"
    return 1
  fi
  chmod -R go-rwx "$dir"

  {
    printf 'id=%s\n' "$id"
    printf 'reason=%s\n' "$reason"
    printf 'date=%s\n' "$(date '+%F %T %z')"
    printf 'system=%s\n' "$(uname -srm)"
    printf 'dev=%s\n' "${DEV_VERSION:-}"
    printf 'claude=%s\n' "$(claude_version)"
    printf 'source=%s\n' "$CLAUDE_HOME"
    printf 'size_kb=%s\n' "${needed:-0}"
    printf 'sizes:\n'
    (cd "$dir" && find files -type f -printf '%s  %p\n' | sort -k2) || true
    printf 'files:\n'
    (cd "$dir" && find files -type f -print0 | sort -z | xargs -0 -r sha256sum) || true
  } > "$dir/MANIFEST"
  chmod 600 "$dir/MANIFEST"

  claude_log "backup $id ($reason)"
  ok "backup  ${dir/#$HOME/\~}" >&2
  printf '%s\n' "$id"
}

claude_backup_valid() {
  local dir="$1"
  [[ -f "$dir/MANIFEST" ]] || return 1
  (cd "$dir" && sed -n '/^files:$/,$p' MANIFEST | tail -n +2 | sha256sum -c --quiet - >/dev/null 2>&1)
}

claude_backup_cmd() {
  claude_options "$@"
  has jq || die "falta o jq — instale com: sudo apt install jq"
  claude_lock
  step "BACKUP DO CLAUDE CODE"
  local id
  id="$(claude_backup_create manual)" || die "o backup falhou"
  hint "para voltar a ele: $DEV claude restore $id"
  blank
}

claude_backup_list() {
  step "BACKUPS DO CLAUDE CODE"
  local root dir found=0
  root="$(claude_backup_root)"
  for dir in "$root"/*/; do
    [[ -f "$dir/MANIFEST" ]] || continue
    found=1
    printf '  %-34s %-12s %s\n' "$(basename "$dir")" \
      "$(sed -n 's/^reason=//p' "$dir/MANIFEST" || true)" \
      "$(du -sh "$dir" 2>/dev/null | cut -f1 || true)"
  done
  (( found )) || info "nenhum backup ainda"
  blank
  (( found )) && hint "restaurar: $DEV claude restore <id>"
  return 0
}

# --------------------------------------------------------------- restauração
claude_restore() {
  local id="${1:-}"
  [[ $# -gt 0 ]] && shift
  claude_options "$@"
  if [[ -z "$id" || "$id" == -* ]]; then
    claude_backup_list
    return 0
  fi
  local dir item
  dir="$(claude_backup_root)/$id"
  [[ -f "$dir/MANIFEST" ]] || die "não há backup $id — veja a lista com: $DEV claude restore"
  has jq || die "falta o jq — instale com: sudo apt install jq"
  if grep -q '^project=' "$dir/MANIFEST"; then
    claude_project_restore "$dir"
    return
  fi
  claude_lock

  step "RESTAURAR $id"
  label "criado em" "$(sed -n 's/^date=//p' "$dir/MANIFEST" || true)"
  label "motivo" "$(sed -n 's/^reason=//p' "$dir/MANIFEST" || true)"
  claude_backup_valid "$dir" || die "o backup $id não confere com o MANIFEST — não restauro um backup corrompido"
  blank
  for item in "${CLAUDE_BACKUP_ITEMS[@]}"; do
    [[ -e "$dir/files/claude/$item" || -L "$dir/files/claude/$item" ]] && info "${CLAUDE_HOME/#$HOME/\~}/$item"
  done
  [[ -f "$dir/files/mcp.json" ]] && info "servidores MCP do usuário (mcpServers do ~/.claude.json)"
  info "estado do dev claude"
  hint "o que não existia no backup fica como está; login, sessões e histórico não mudam"
  if (( CLAUDE_PLAN )); then
    blank
    info "apenas simulação (--plan); nada foi modificado"
    return 0
  fi
  blank
  claude_confirm "substituir a configuração atual por esta?" || { info "nada foi modificado"; return 0; }
  claude_warn_running

  local current
  current="$(claude_backup_create pre-restore)" || die "o backup da configuração atual falhou — nada foi restaurado"

  for item in "${CLAUDE_BACKUP_ITEMS[@]}"; do
    [[ -e "$dir/files/claude/$item" || -L "$dir/files/claude/$item" ]] || continue
    rm -rf "${CLAUDE_HOME:?}/$item"
    mkdir -p "$(dirname "$CLAUDE_HOME/$item")"
    cp -a "$dir/files/claude/$item" "$CLAUDE_HOME/$item"
  done
  if [[ -f "$dir/files/mcp.json" ]]; then
    if [[ -f "$CLAUDE_JSON" ]]; then
      json_edit "$CLAUDE_JSON" '.mcpServers = $saved[0].mcpServers' --slurpfile saved "$dir/files/mcp.json" \
        || die "não consegui restaurar os servidores MCP"
    else
      (umask 077; cp "$dir/files/mcp.json" "$CLAUDE_JSON")
    fi
  fi
  rm -rf "$DEV_CLAUDE/state"
  mkdir -p "$DEV_CLAUDE/state"
  cp -a "$dir/files/state/." "$DEV_CLAUDE/state/" 2>/dev/null || true
  claude_log "restore $id (antes: $current)"

  ok "configuração do backup $id restaurada"
  hint "a configuração de antes ficou no backup $current"
  hint "plugins restaurados que não estão no cache do Claude Code voltam pelo /plugin"
  hint "reinicie o Claude Code"
  blank
}

# ---------------------------------------------------------------------- reset
claude_reset_wanted() {
  local kind="$1"
  (( ${#CLAUDE_RESET_ONLY[@]} )) || return 0
  line_in "$kind" < <(printf '%s\n' "${CLAUDE_RESET_ONLY[@]}")
}

claude_reset_only() {
  local list="$1" kind kinds=()
  IFS=',' read -ra kinds <<<"$list"
  for kind in "${kinds[@]}"; do
    kind="${kind// /}"
    [[ -n "$kind" ]] || continue
    line_in "$kind" < <(printf '%s\n' "${CLAUDE_RESET_KINDS[@]}") \
      || die "tipo desconhecido: $kind — os tipos são: ${CLAUDE_RESET_KINDS[*]}"
    CLAUDE_RESET_ONLY+=("$kind")
  done
}

# Um item por linha: tipo<TAB>nome<TAB>descrição. O nome é o que o reset usa
# para remover; a descrição é o que o usuário vê.
claude_foreign_items() {
  has jq || return 0
  local id name dir file kind owned_plugins=() owned_mcps=() owned_skills=() owned_agents=() owned_hooks
  mapfile -t owned_plugins < <(claude_owned_plugins)
  mapfile -t owned_agents < <(claude_owned_agents)
  mapfile -t owned_mcps < <(claude_owned_mcps)
  mapfile -t owned_skills < <(claude_owned_skills)
  owned_hooks="$(claude_owned_hooks | jq -R . | jq -sc . || true)"
  [[ -n "$owned_hooks" ]] || owned_hooks='[]'

  if claude_reset_wanted plugins && has claude; then
    while IFS= read -r id; do
      [[ -n "$id" ]] || continue
      line_in "$id" < <(printf '%s\n' "${owned_plugins[@]}") && continue
      printf 'plugin\t%s\tplugin %s\n' "$id" "$id"
    done < <(claude_user_plugins)
    while IFS= read -r name; do
      [[ -n "$name" && "$name" != "$CLAUDE_OFFICIAL_MARKETPLACE" ]] || continue
      line_in "$name" < <(printf '%s\n' "${owned_plugins[@]#*@}") && continue
      printf 'marketplace\t%s\tmarketplace %s\n' "$name" "$name"
    done < <(claude_marketplace_names)
  fi

  if claude_reset_wanted mcp; then
    while IFS= read -r name; do
      [[ -n "$name" ]] || continue
      line_in "$name" < <(printf '%s\n' "${owned_mcps[@]}") && continue
      printf 'mcp\t%s\tservidor MCP %s  (%s)\n' "$name" "$name" "$(claude_mcp_command "$name" | cut -c1-60 || true)"
    done < <(claude_mcp_names)
  fi

  if claude_reset_wanted skills; then
    for dir in "$CLAUDE_HOME"/skills/*; do
      [[ -e "$dir" || -L "$dir" ]] || continue
      name="$(basename "$dir")"
      # synced é do próprio Claude Code (skills da conta).
      [[ "$name" == synced ]] && continue
      line_in "$name" < <(printf '%s\n' "${owned_skills[@]}") && continue
      printf 'skill\t%s\tskill %s\n' "$name" "$name"
    done
  fi

  for kind in commands agents; do
    claude_reset_wanted "$kind" || continue
    for dir in "$CLAUDE_HOME/$kind"/*; do
      [[ -e "$dir" || -L "$dir" ]] || continue
      name="$(basename "$dir")"
      [[ "$kind" == agents ]] && line_in "$name" < <(printf '%s\n' "${owned_agents[@]}") && continue
      printf '%s\t%s\t%s %s\n' "${kind%s}" "$name" "$([[ $kind == commands ]] && echo comando || echo agente)" "$name"
    done
  done

  if claude_reset_wanted hooks; then
    for dir in "$CLAUDE_HOME"/hooks/*; do
      [[ -e "$dir" || -L "$dir" ]] || continue
      printf 'hookfile\t%s\tscript de hook %s\n' "$(basename "$dir")" "$(basename "$dir")"
    done
    for file in settings.json settings.local.json; do
      [[ -f "$CLAUDE_HOME/$file" ]] || continue
      jq -r --argjson owned "$owned_hooks" '
        .hooks // {} | to_entries[] | .key as $event | .value[]? | (.hooks // [])[]
        | (.command // .type // "?") as $c
        | select(any($owned[]; . == $c) | not)
        | "\($event): \($c)"' "$CLAUDE_HOME/$file" 2>/dev/null \
        | while IFS= read -r name; do
            printf 'hook\t%s\thook %s  (%s)\n' "$file" "${name:0:70}" "$file"
          done || true
    done
  fi

  if claude_reset_wanted statusline; then
    for file in settings.json settings.local.json; do
      [[ -f "$CLAUDE_HOME/$file" ]] || continue
      jq -e '.statusLine' "$CLAUDE_HOME/$file" >/dev/null 2>&1 || continue
      printf 'statusline\t%s\tstatusline  (%s)\n' "$file" \
        "$(jq -r '.statusLine.command // .statusLine.type // ""' "$CLAUDE_HOME/$file" 2>/dev/null | cut -c1-60 || true)"
    done
  fi

  if claude_reset_wanted instructions; then
    local lines
    if [[ -f "$CLAUDE_HOME/CLAUDE.md" ]]; then
      lines="$(claude_instructions_foreign "$CLAUDE_HOME/CLAUDE.md" | grep -c . || true)"
      (( lines > 0 )) && printf 'instructions\tCLAUDE.md\tinstruções globais em CLAUDE.md (%s linha(s))\n' "$lines"
    fi
    if [[ -f "$CLAUDE_HOME/RTK.md" ]] && ! claude_recorded rtk; then
      printf 'instructions\tRTK.md\tinstruções do RTK em RTK.md\n'
    fi
  fi
  return 0
}

# Linhas do CLAUDE.md global que não são do dev: fora o bloco do dev e a
# referência ao RTK.md, quando os dois são do dev.
claude_instructions_foreign() {
  local file="$1" line
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "${line//[[:space:]]/}" ]] && continue
    claude_recorded rtk && [[ "$line" == "@RTK.md" ]] && continue
    printf '%s\n' "$line"
  done < <(if claude_recorded dev; then claude_dev_without_block "$file"; else cat "$file"; fi)
}

claude_foreign_show() {
  local item kind name description
  for item in "$@"; do
    IFS=$'\t' read -r kind name description <<<"$item"
    printf '  %s•%s  %s\n' "$C_DIM" "$C_RESET" "$description"
  done
}

# Remove os itens listados por claude_foreign_items. O backup já foi feito.
claude_reset_apply() {
  local item kind name description rc=0 owned_hooks
  owned_hooks="$(claude_owned_hooks | jq -R . | jq -sc . || true)"
  [[ -n "$owned_hooks" ]] || owned_hooks='[]'
  step "RESET"
  for item in "$@"; do
    IFS=$'\t' read -r kind name description <<<"$item"
    [[ "$kind" == plugin ]] || continue
    claude_exec "remover o plugin $name" claude plugin uninstall "$name" --scope user || rc=1
  done
  for item in "$@"; do
    IFS=$'\t' read -r kind name description <<<"$item"
    case "$kind" in
      marketplace)
        claude_exec "remover o marketplace $name" claude plugin marketplace remove "$name" || rc=1
        json_edit "$CLAUDE_SETTINGS" 'if .extraKnownMarketplaces then del(.extraKnownMarketplaces[$n]) else . end' \
          --arg n "$name" || rc=1 ;;
      mcp)
        claude_exec "remover o servidor MCP $name" claude mcp remove "$name" --scope user || rc=1 ;;
      skill)    rm -rf "${CLAUDE_HOME:?}/skills/$name";   ok "skill $name removida" ;;
      command)  rm -rf "${CLAUDE_HOME:?}/commands/$name"; ok "comando $name removido" ;;
      agent)    rm -rf "${CLAUDE_HOME:?}/agents/$name";   ok "agente $name removido" ;;
      hookfile) rm -rf "${CLAUDE_HOME:?}/hooks/$name";    ok "script de hook $name removido" ;;
      hook)
        json_edit "$CLAUDE_HOME/$name" '
          if .hooks then
            .hooks |= (with_entries(.value |= [ .[]? | .hooks = [ (.hooks // [])[]
                         | select((.command // .type // "?") as $c | any($owned[]; . == $c)) ]
                       | select(.hooks | length > 0) ])
                     | with_entries(select(.value | length > 0)))
            | if .hooks == {} then del(.hooks) else . end
          else . end' --argjson owned "$owned_hooks" || rc=1 ;;
      statusline)
        json_edit "$CLAUDE_HOME/$name" 'del(.statusLine)' && ok "statusline removida de $name" || rc=1 ;;
      instructions)
        if [[ "$name" == CLAUDE.md ]]; then
          claude_instructions_reset || rc=1
        else
          rm -f "${CLAUDE_HOME:?}/$name"; ok "$name removido"
        fi ;;
    esac
  done
  claude_hooks_report
  claude_forget
  claude_log "reset: $# item(ns) (saída $rc)"
  return "$rc"
}

# O CLAUDE.md global fica só com o que é do dev: a referência ao RTK.md, quando
# o RTK é do dev, e o bloco do dev; vazio, sai.
claude_instructions_reset() {
  local file="$CLAUDE_HOME/CLAUDE.md" keep_rtk=0 keep_block=0
  [[ -f "$file" ]] || return 0
  claude_recorded rtk && grep -qx '@RTK.md' "$file" && keep_rtk=1
  claude_recorded dev && grep -qxF "$CLAUDE_DEV_BLOCK_BEGIN" "$file" && keep_block=1
  if (( keep_rtk || keep_block )); then
    {
      if (( keep_rtk )); then printf '@RTK.md\n'; fi
      if (( keep_rtk && keep_block )); then printf '\n'; fi
      if (( keep_block )); then claude_dev_block; fi
    } > "$file.tmp" && mv "$file.tmp" "$file"
    ok "CLAUDE.md global ficou só com o que é do dev"
  else
    rm -f "$file"
    ok "CLAUDE.md global removido"
  fi
}

claude_hooks_report() {
  local file
  for file in settings.json settings.local.json; do
    [[ -f "$CLAUDE_HOME/$file" ]] || continue
    if jq -e '.hooks' "$CLAUDE_HOME/$file" >/dev/null 2>&1; then
      ok "hooks de $file: só os do dev"
    fi
  done
  return 0
}

claude_reset_cmd() {
  local args=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --only)   [[ -n "${2:-}" ]] || die "--only pede uma lista: ${CLAUDE_RESET_KINDS[*]}"
                claude_reset_only "$2"; shift ;;
      --only=*) claude_reset_only "${1#*=}" ;;
      *)        args+=("$1") ;;
    esac
    shift
  done
  claude_options "${args[@]}"
  claude_require
  claude_lock

  step "RESET DO CLAUDE CODE"
  local foreign=()
  mapfile -t foreign < <(claude_foreign_items)
  [[ -n "${foreign[0]:-}" ]] || foreign=()
  if (( ${#foreign[@]} == 0 )); then
    ok "nada de outras instalações para tirar"
    blank
    return 0
  fi
  info "sai (${#foreign[@]} item(ns)):"
  claude_foreign_show "${foreign[@]}"
  blank
  info "fica: login, sessões, histórico, projetos, o que o dev instalou e o que o dev não reconhece"
  hint "tipos: ${CLAUDE_RESET_KINDS[*]} — escolha com --only"
  if (( CLAUDE_PLAN )); then
    blank
    info "apenas simulação (--plan); nada foi modificado"
    return 0
  fi
  blank
  if (( ! CLAUDE_YES )); then
    [[ -t 0 ]] || die "o reset remove configuração: sem terminal, só com --yes"
    confirm "remover esses ${#foreign[@]} item(ns)? (backup antes)" n || { info "nada foi modificado"; return 0; }
  fi
  claude_warn_running

  local id
  id="$(claude_backup_create reset)" || die "o backup falhou — nada foi removido"
  if claude_reset_apply "${foreign[@]}"; then
    blank
    ok "reset concluído"
  else
    blank
    warn "o reset terminou com falhas — veja $CLAUDE_LOG"
  fi
  hint "para desfazer: $DEV claude restore $id"
  hint "reinicie o Claude Code"
  blank
}
