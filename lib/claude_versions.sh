#!/usr/bin/env bash
# Versões fixadas das ferramentas de IA: de onde vem a última de cada uma e a
# troca no versions.sh. Base do dev claude outdated (só lista) e do dev claude
# upgrade (troca a versão fixada e instala). O dev claude update não muda o
# versions.sh: aplica o que ele fixa.
#
# As origens são as mesmas de onde o dev instala: o registro do npm (a tag
# latest) e a última release do GitHub, que nunca é uma pré-release.

# id|variável no versions.sh|origem (npm:<pacote> ou github:<dono>/<repo>)
CLAUDE_PINNED=(
  "impeccable|IMPECCABLE_VERSION|npm:impeccable"
  "rtk|RTK_VERSION|github:rtk-ai/rtk"
  "caveman|CAVEMAN_VERSION|github:JuliusBrussee/caveman"
  "playwright|PLAYWRIGHT_MCP_VERSION|npm:@playwright/mcp"
  "skills|SKILLS_CLI_VERSION|npm:skills"
)

# Os que o upgrade troca. O skills CLI só instala o Caveman: o outdated o
# mostra, e a troca dele é à mão no versions.sh.
CLAUDE_UPGRADABLE=(impeccable rtk caveman playwright)

CLAUDE_VERSIONS_FILE="$DEV_ROOT/versions.sh"

claude_pinned_field() {
  local id="$1" field="$2" entry
  for entry in "${CLAUDE_PINNED[@]}"; do
    [[ "${entry%%|*}" == "$id" ]] || continue
    IFS='|' read -ra entry <<<"$entry"
    printf '%s\n' "${entry[$field]}"
    return 0
  done
  return 1
}

claude_version_var()    { claude_pinned_field "$1" 1; }
claude_version_source() { claude_pinned_field "$1" 2; }

claude_upgradable() { line_in "$1" < <(printf '%s\n' "${CLAUDE_UPGRADABLE[@]}"); }

# Versão sem o "v" da tag; é assim que o dev compara e mostra.
claude_version_bare() { printf '%s\n' "${1#v}"; }

# A versão fixada hoje, sem "v".
claude_version_pinned() {
  local var
  var="$(claude_version_var "$1")" || return 1
  claude_version_bare "${!var}"
}

# O valor no formato da variável: as tags do Caveman levam "v"; as outras, não.
claude_version_value() {
  case "$1" in
    caveman) printf 'v%s\n' "$2" ;;
    *)       printf '%s\n' "$2" ;;
  esac
}

# Corpo de uma URL, ou falha. Sem login: a API do GitHub aceita 60 consultas
# por hora por endereço, e o dev faz poucas.
claude_http_get() {
  curl -fsSL --retry 2 --max-time 15 "$1" 2>/dev/null
}

# Código HTTP de uma URL; vazio quando a origem não responde.
claude_http_code() {
  local code
  code="$(curl -sL -o /dev/null --retry 2 --max-time 15 -w '%{http_code}' "$1" 2>/dev/null || true)"
  [[ "$code" == 000 ]] && code=""
  printf '%s\n' "$code"
}

# Última versão estável publicada, sem "v". Falha quando a origem não responde.
claude_version_latest() {
  local source body version
  source="$(claude_version_source "$1")" || return 1
  case "$source" in
    npm:*)
      body="$(claude_http_get "https://registry.npmjs.org/${source#npm:}/latest")" || return 1
      version="$(jq -r '.version // empty' <<<"$body" 2>/dev/null || true)" ;;
    github:*)
      body="$(claude_http_get "https://api.github.com/repos/${source#github:}/releases/latest")" || return 1
      version="$(jq -r '.tag_name // empty' <<<"$body" 2>/dev/null || true)" ;;
  esac
  [[ -n "$version" ]] || return 1
  claude_version_bare "$version"
}

# A versão existe na origem? 0 sim, 1 não existe, 2 a origem não respondeu.
claude_version_exists() {
  local id="$1" version="$2" source url code
  source="$(claude_version_source "$id")" || return 1
  case "$source" in
    npm:*)    url="https://registry.npmjs.org/${source#npm:}/$version" ;;
    github:*) url="https://api.github.com/repos/${source#github:}/releases/tags/v$version" ;;
  esac
  code="$(claude_http_code "$url")"
  case "$code" in
    200) return 0 ;;
    404) return 1 ;;
    *)   return 2 ;;
  esac
}

# Sha256 dos binários do RTK de uma release, pelo checksums.txt dela: uma
# linha "x86_64 <sha>" e uma "aarch64 <sha>". Falha se faltar algum.
claude_rtk_checksums() {
  local version="$1" body target sha
  body="$(claude_http_get "https://github.com/rtk-ai/rtk/releases/download/v$version/checksums.txt")" || return 1
  for target in x86_64 aarch64; do
    sha="$(awk -v name="rtk-$target-unknown-linux-musl.tar.gz" '$2 == name { print $1 }' <<<"$body" || true)"
    [[ "$sha" =~ ^[0-9a-f]{64}$ ]] || return 1
    printf '%s %s\n' "$target" "$sha"
  done
}

# Variáveis do versions.sh que mudam junto quando um componente sobe.
claude_version_vars() {
  claude_version_var "$1"
  if [[ "$1" == rtk ]]; then
    printf '%s\n' RTK_SHA256_X86_64 RTK_SHA256_AARCH64
  fi
  return 0
}

# A linha de uma variável no versions.sh, como está.
claude_version_line() {
  grep -m1 "^$1=" "$CLAUDE_VERSIONS_FILE" || true
}

# Reescreve o versions.sh trocando uma linha por meio do awk dado; o arquivo
# só muda se o awk achar a variável.
claude_versions_rewrite() {
  local var="$1" program="$2" tmp
  shift 2
  tmp="$(mktemp "$CLAUDE_VERSIONS_FILE.XXXXXX")"
  if ! awk -v var="$var" "$@" "$program" "$CLAUDE_VERSIONS_FILE" > "$tmp"; then
    rm -f "$tmp"
    bad "não achei $var em ${CLAUDE_VERSIONS_FILE/#$HOME/\~}"
    return 1
  fi
  chmod --reference="$CLAUDE_VERSIONS_FILE" "$tmp" 2>/dev/null || true
  mv "$tmp" "$CLAUDE_VERSIONS_FILE"
}

# Grava VAR="valor" no versions.sh, com o comentário na mesma coluna, e no
# processo atual: o versions.sh foi carregado na partida.
claude_version_pin() {
  local var="$1" value="$2"
  # shellcheck disable=SC2016
  claude_versions_rewrite "$var" '
    BEGIN { prefix = var "=\"" }
    !done && index($0, prefix) == 1 {
      rest = substr($0, length(prefix) + 1)
      close_at = index(rest, "\"")
      if (close_at) {
        after = substr(rest, close_at + 1)
        head = prefix value "\""
        if (match(after, /^[ \t]*#/)) {
          width = length(prefix) + close_at + RLENGTH - 1
          pad = width - length(head)
          if (pad < 1) pad = 1
          printf "%s%" pad "s%s\n", head, "", substr(after, RLENGTH)
        } else {
          print head after
        }
        done = 1
        next
      }
    }
    { print }
    END { exit done ? 0 : 1 }' -v value="$value" || return 1
  printf -v "$var" '%s' "$value"
}

# Devolve uma linha guardada por claude_version_line, no arquivo e no processo.
claude_version_restore() {
  local var="$1" line="$2" value
  [[ -n "$line" ]] || return 0
  # shellcheck disable=SC2016
  claude_versions_rewrite "$var" '
    !done && index($0, var "=") == 1 { print line; done = 1; next }
    { print }
    END { exit done ? 0 : 1 }' -v line="$line" || return 1
  value="${line#*=\"}"
  printf -v "$var" '%s' "${value%%\"*}"
}

# 0 quando a primeira versão é mais nova que a segunda.
claude_version_newer() {
  [[ "$1" != "$2" && "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1 || true)" == "$1" ]]
}

# ------------------------------------------------------------------ outdated
# Fixada x última publicada de cada ferramenta. Só consulta: nada muda, e a
# saída é 0 mesmo com versões atrasadas ou origem fora do ar.
claude_outdated() {
  (( $# == 0 )) || die "uso: $DEV claude outdated"
  has jq || die "falta o jq — instale com: sudo apt install jq"
  step "VERSÕES FIXADAS  ${C_DIM}no versions.sh, comparadas com a última publicada${C_RESET}"
  local entry id pinned latest state detail behind=() silent=0
  for entry in "${CLAUDE_PINNED[@]}"; do
    id="${entry%%|*}"
    pinned="$(claude_version_pinned "$id")"
    if ! latest="$(claude_version_latest "$id")"; then
      state="missing"; detail="$pinned; a origem não respondeu"
      silent=1
    elif [[ "$latest" == "$pinned" ]]; then
      state="ok"; detail="$pinned, a última"
    elif claude_version_newer "$latest" "$pinned"; then
      state="outdated"; detail="$pinned, saiu a $latest"
      behind+=("$id")
    else
      state="ok"; detail="$pinned (a última publicada é a $latest)"
    fi
    printf '  %s  %-12s %s\n' "$(claude_mark "$state")" "$id" "$detail"
  done
  blank
  if (( ${#behind[@]} == 0 )); then
    if (( silent )); then
      info "as que responderam estão na última versão; tente de novo mais tarde"
    else
      ok "todas na última versão publicada"
    fi
  fi
  for id in "${behind[@]}"; do
    if claude_upgradable "$id"; then
      hint "$DEV claude upgrade $id"
    else
      hint "$id: troque $(claude_version_var "$id") no versions.sh à mão (só instala o Caveman)"
    fi
  done
  blank
  return 0
}

# ------------------------------------------------------------------- upgrade
# Troca a versão fixada no versions.sh e instala a nova. Cada argumento é um
# componente, com a versão depois do @ (sem ela, a última publicada). Sem
# argumentos, vale para cada componente com versão fixada que o dev instalou.
# Nada é commitado: o diff fica para o usuário.
claude_upgrade() {
  local targets=()
  while (( $# )); do
    case "$1" in
      --plan|-n|--dry-run) CLAUDE_PLAN=1 ;;
      --yes|-y)            CLAUDE_YES=1 ;;
      -*)                  die "opção desconhecida: $1" ;;
      *)                   targets+=("$1") ;;
    esac
    shift
  done

  local arg id seen=()
  for arg in "${targets[@]}"; do
    id="${arg%%@*}"
    if ! claude_upgradable "$id"; then
      claude_component_known "$id" \
        && die "o $id não tem versão fixada no dev — o upgrade vale para: ${CLAUDE_UPGRADABLE[*]}"
      die "componente desconhecido: $id — o upgrade vale para: ${CLAUDE_UPGRADABLE[*]}"
    fi
    line_in "$id" < <(printf '%s\n' "${seen[@]}") && die "o $id aparece mais de uma vez"
    seen+=("$id")
  done
  claude_require
  claude_lock

  step "VERSÕES"
  if (( ${#targets[@]} == 0 )); then
    for id in "${CLAUDE_UPGRADABLE[@]}"; do
      if claude_recorded "$id"; then
        targets+=("$id")
      else
        printf '  %s  %-12s %s\n' "$(claude_mark missing)" "$id" "pulado: não foi instalado pelo dev"
      fi
    done
  fi

  local rc=0 wanted pinned found checksums
  local up_ids=() up_from=() up_to=() up_sha=()
  for arg in "${targets[@]}"; do
    id="${arg%%@*}"
    wanted=""
    [[ "$arg" == *@* ]] && wanted="$(claude_version_bare "${arg#*@}")"
    pinned="$(claude_version_pinned "$id")"
    if [[ -z "$wanted" || "$wanted" == latest ]]; then
      if ! wanted="$(claude_version_latest "$id")"; then
        printf '  %s  %-12s %s\n' "$(claude_mark failed)" "$id" "a origem não respondeu; fica na $pinned"
        rc=1
        continue
      fi
    else
      found=0
      claude_version_exists "$id" "$wanted" || found=$?
      case "$found" in
        1) die "$id: a versão $wanted não existe em $(claude_version_source "$id")" ;;
        2) die "$id: a origem não respondeu; não consegui conferir a versão $wanted" ;;
      esac
    fi
    if [[ "$wanted" == "$pinned" ]]; then
      printf '  %s  %-12s %s\n' "$(claude_mark ok)" "$id" "$pinned, já é a fixada"
      continue
    fi
    checksums=""
    if [[ "$id" == rtk ]] && ! checksums="$(claude_rtk_checksums "$wanted")"; then
      printf '  %s  %-12s %s\n' "$(claude_mark failed)" "$id" "sem os sha256 da $wanted no checksums.txt da release; fica na $pinned"
      rc=1
      continue
    fi
    if claude_version_newer "$pinned" "$wanted"; then
      printf '  %s  %-12s %s\n' "$(claude_mark warn)" "$id" "$pinned → $wanted (versão mais antiga)"
    else
      printf '  %s  %-12s %s\n' "$(claude_mark outdated)" "$id" "$pinned → $wanted"
    fi
    up_ids+=("$id"); up_from+=("$pinned"); up_to+=("$wanted")
    up_sha+=("$(awk '{ print $2 }' <<<"$checksums" | paste -sd' ' || true)")
  done

  if (( ${#up_ids[@]} == 0 )); then
    blank
    info "nada a trocar no versions.sh"
    blank
    return "$rc"
  fi
  if (( CLAUDE_PLAN )); then
    blank
    info "trocaria a versão fixada no versions.sh e instalaria: ${up_ids[*]}"
    info "apenas simulação (--plan); nada foi modificado"
    return "$rc"
  fi
  blank
  claude_confirm "trocar a versão fixada e instalar ${up_ids[*]}?" || { info "nada foi modificado"; return 0; }
  claude_warn_running
  claude_backup_create "upgrade" >/dev/null || die "o backup falhou — nada foi modificado"

  local i node_needed=0
  for id in "${up_ids[@]}"; do
    line_in "$id" < <(printf '%s\n' "${CLAUDE_NODE_COMPONENTS[@]}") && node_needed=1
  done
  if (( node_needed )) && ! claude_node_ready; then
    step "NODE DO DEV"
    claude_node_install || warn "sem o Node do dev, impeccable, caveman e playwright não instalam"
  fi

  local var vars=() lines=() applied results=() changed=()
  for i in "${!up_ids[@]}"; do
    id="${up_ids[$i]}"
    step "$("claude_${id}_title")"
    mapfile -t vars < <(claude_version_vars "$id")
    lines=()
    for var in "${vars[@]}"; do lines+=("$(claude_version_line "$var")"); done
    applied=0
    if claude_upgrade_pin "$id" "${up_to[$i]}" "${up_sha[$i]}"; then
      if claude_recorded "$id"; then
        ( "claude_${id}_update" ) && applied=1
      else
        ( "claude_${id}_install" ) && applied=1
      fi
    fi
    claude_forget
    if (( applied )); then
      results+=("ok|$id|${up_from[$i]} → ${up_to[$i]}")
      changed+=("$id ${up_to[$i]}")
      continue
    fi
    for var in "${!vars[@]}"; do
      claude_version_restore "${vars[$var]}" "${lines[$var]}" || true
    done
    results+=("failed|$id|a ${up_to[$i]} falhou; o versions.sh voltou para a ${up_from[$i]} (veja $CLAUDE_LOG)")
    rc=1
  done

  claude_log "upgrade: ${changed[*]:-nada} (saída $rc)"
  claude_upgrade_report "${results[@]}"
  (( ${#changed[@]} )) && claude_upgrade_diff "${changed[@]}"
  hint "reinicie o Claude Code para carregar as mudanças"
  blank
  return "$rc"
}

# Grava no versions.sh a versão (e, no rtk, os sha256 "x86_64 aarch64").
claude_upgrade_pin() {
  local id="$1" version="$2" shas="$3" var sha_x86 sha_arm
  var="$(claude_version_var "$id")"
  claude_version_pin "$var" "$(claude_version_value "$id" "$version")" || return 1
  [[ "$id" == rtk ]] || return 0
  read -r sha_x86 sha_arm <<<"$shas"
  claude_version_pin RTK_SHA256_X86_64 "$sha_x86" && claude_version_pin RTK_SHA256_AARCH64 "$sha_arm"
}

claude_upgrade_report() {
  step "RESULTADO"
  local row state id detail failed=()
  for row in "$@"; do
    IFS='|' read -r state id detail <<<"$row"
    printf '  %s  %-12s %s\n' "$(claude_mark "$state")" "$id" "$detail"
    [[ "$state" == failed ]] && failed+=("$id")
  done
  for id in "${failed[@]}"; do
    hint "para deixar o $id como o versions.sh fixa: $DEV claude update --component $id"
  done
  return 0
}

# O diff do versions.sh e o commit sugerido; o git fica com o usuário.
claude_upgrade_diff() {
  local root="${DEV_ROOT/#$HOME/\~}" message
  message="$(printf '%s, ' "$@")"
  message="chore(claude): ${message%, }"
  blank
  if has git && git -C "$DEV_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git -C "$DEV_ROOT" --no-pager diff --no-color -- versions.sh | sed 's/^/     /' || true
    blank
    hint "para o time receber a versão nova, commite o versions.sh:"
    hint "git -C $root commit -m \"$message\" versions.sh"
  else
    info "versão fixada trocada em $root/versions.sh"
  fi
}
