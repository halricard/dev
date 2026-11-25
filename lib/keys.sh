#!/usr/bin/env bash
# Chaves das ferramentas do Claude Code: "dev agent key <ferramenta>".
#
# Cada chave fica em ~/.dev/config (permissão 600), com o nome da variável de
# ambiente que a substitui. Nunca vai para o projeto, para o git nem para a
# linha de comando: o dev a entrega por variável de ambiente aos servidores MCP
# que ele mesmo inicia.

KEY_TOOLS=(context7)

CONTEXT7_API="https://context7.com/api"
CONTEXT7_KEYS_URL="https://context7.com/dashboard"

# Chaves e bloco do ~/.bashrc de ferramentas que saíram do dev (o GitHub e o
# Penpot); o "dev agent update" os apaga desta máquina.
KEY_RETIRED_VARS=(GITHUB_PAT PENPOT_MCP_KEY)
KEY_PROFILE_FILE="$HOME/.bashrc"
KEY_PROFILE_START="# >>> dev agent key >>>"
KEY_PROFILE_END="# <<< dev agent key <<<"

key_known() { [[ " ${KEY_TOOLS[*]} " == *" $1 "* ]]; }

key_var() {
  case "$1" in
    context7) printf 'CONTEXT7_API_KEY\n' ;;
    *)        return 1 ;;
  esac
}

key_title() {
  case "$1" in
    context7) printf 'Context7\n' ;;
    *)        return 1 ;;
  esac
}

key_label() {
  case "$1" in
    context7) printf 'chave de API do Context7\n' ;;
    *)        return 1 ;;
  esac
}

key_create_url() {
  case "$1" in
    context7) printf '%s\n' "$CONTEXT7_KEYS_URL" ;;
    *)        return 1 ;;
  esac
}

# A variável de ambiente vence a configuração da máquina.
key_value() {
  local var
  var="$(key_var "$1")" || return 1
  if [[ -n "${!var:-}" ]]; then
    printf '%s\n' "${!var}"
    return 0
  fi
  config_get "$var"
}

key_source() {
  local var
  var="$(key_var "$1")" || return 1
  if [[ -n "${!var:-}" ]]; then
    printf 'variável %s\n' "$var"
  else
    printf '%s\n' "${DEV_CONFIG/#"$HOME"/\~}"
  fi
}

# Mostra só o começo e o fim da chave.
key_masked() {
  local key="$1"
  if (( ${#key} > 12 )); then
    printf '%s…%s\n' "${key:0:7}" "${key: -4}"
  else
    printf '…\n'
  fi
}

# Confere a chave no serviço. Ela vai pela entrada padrão do curl, não pela
# linha de comando, para não aparecer na lista de processos.
# Retorno: 0 aceita, 1 recusada, 2 sem resposta, 3 o serviço não confere.
key_check() {
  local tool="$1" key="$2" url code
  case "$tool" in
    context7) url="$CONTEXT7_API/v2/libs/search?libraryName=laravel&query=routing" ;;
    *)        return 3 ;;
  esac
  code="$(printf 'Authorization: Bearer %s\n' "$key" \
    | curl -s -o /dev/null -w '%{http_code}' --max-time 15 -H @- "$url" 2>/dev/null)" || code=""
  case "$code" in
    2??)     return 0 ;;
    401|403) return 1 ;;
    *)       return 2 ;;
  esac
}

# Pede a chave sem eco no terminal; fora de um terminal, lê uma linha da
# entrada padrão (para "echo chave | dev agent key context7").
key_read() {
  local key=""
  if [[ -t 0 ]]; then
    read -r -s -p "  ?  $(key_label "$1") (não aparece ao digitar): " key || true
    printf '\n' >&2
  else
    IFS= read -r key || true
  fi
  printf '%s\n' "$key"
  blank
}

key_usage() {
  local tools="${KEY_TOOLS[*]}"
  printf 'uso: %s key [%s] [--remove]\n' "${DEV_COMMAND:-$DEV agent}" "${tools// /|}"
}

cmd_key() {
  local tool="${1:-}"; shift || true
  [[ -n "$tool" ]] || { key_status; return 0; }
  key_known "$tool" || die "ferramenta sem chave: $tool ($(key_usage))"
  key_set "$tool" "$@"
}

key_set() {
  local tool="$1" key="" var title
  var="$(key_var "$tool")"
  title="$(key_title "$tool")"
  case "${2:-}" in
    --remove|-r)
      config_unset "$var"
      ok "$title: chave apagada de ${DEV_CONFIG/#"$HOME"/\~}"
      return 0 ;;
    -*) die "$(key_usage)" ;;
    "") key="$(key_read "$tool")" ;;
    *)  key="$2"
        hint "a chave passada como argumento fica no histórico do shell; prefira: $DEV agent key $tool" ;;
  esac
  key="${key//[[:space:]]/}"
  [[ -n "$key" ]] || die "nada informado — crie em $(key_create_url "$tool")"

  local rc=0
  key_check "$tool" "$key" || rc=$?
  case "$rc" in
    0) ok "aceita pelo $title" ;;
    1) die "o $title recusou — confira em $(key_create_url "$tool")" ;;
    3) info "o $title não tem como conferir a chave daqui; ela será gravada assim mesmo" ;;
    *) warn "não consegui falar com o $title para conferir; será gravada assim mesmo" ;;
  esac
  ensure_tree
  config_set "$var" "$key"
  chmod 600 "$DEV_CONFIG"
  ok "gravada em ${DEV_CONFIG/#"$HOME"/\~}  $(key_masked "$key")"
  if [[ -n "${!var:-}" ]]; then
    warn "a variável $var do ambiente continua valendo no lugar desta"
  fi
  return 0
}

# ------------------------------------------- chaves que saíram do dev
# Apaga desta máquina as chaves do GitHub e do Penpot e o bloco do ~/.bashrc
# que exportava a do Penpot. O resto do ~/.bashrc fica como está.
key_retire() {
  local var gone=()
  # O arquivo, não o config_get: uma variável exportada num terminal antigo
  # pareceria gravada.
  for var in "${KEY_RETIRED_VARS[@]}"; do
    grep -q "^$var=" "$DEV_CONFIG" 2>/dev/null || continue
    config_unset "$var"
    gone+=("$var")
  done
  if (( ${#gone[@]} > 0 )); then
    ok "${DEV_CONFIG/#"$HOME"/\~}  chaves que o dev não usa mais apagadas: ${gone[*]}"
    [[ " ${gone[*]} " == *" GITHUB_PAT "* ]] \
      && hint "revogue o token no GitHub, se ele não servir a mais nada: https://github.com/settings/personal-access-tokens"
  fi
  [[ -f "$KEY_PROFILE_FILE" ]] && grep -qxF "$KEY_PROFILE_START" "$KEY_PROFILE_FILE" || return 0
  local tmp
  tmp="$(mktemp)"
  awk -v a="$KEY_PROFILE_START" -v b="$KEY_PROFILE_END" '
    $0 == a { inside = 1; next }
    $0 == b { inside = 0; next }
    !inside' "$KEY_PROFILE_FILE" > "$tmp"
  cat "$tmp" > "$KEY_PROFILE_FILE"
  rm -f "$tmp"
  ok "${KEY_PROFILE_FILE/#"$HOME"/\~}  bloco do dev agent key removido"
}

key_status() {
  step "CHAVES DAS FERRAMENTAS"
  local tool key
  for tool in "${KEY_TOOLS[@]}"; do
    key="$(key_value "$tool")"
    if [[ -n "$key" ]]; then
      printf '  %b  %-12s %s\n' "${C_GREEN}✔${C_RESET}" "$tool" "$(key_masked "$key")  em $(key_source "$tool")"
    else
      printf '  %b  %-12s %s\n' "${C_DIM}○${C_RESET}" "$tool" "não gravada  ${C_DIM}crie em $(key_create_url "$tool")${C_RESET}"
    fi
  done
  blank
  hint "grave com: $DEV agent key <ferramenta>   (--remove apaga)"
  blank
}
