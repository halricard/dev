#!/usr/bin/env bash
# Pull requests do projeto: dev pr setup grava no dev.conf o provedor (github,
# pelo gh, ou azure, pelo az com a extensão azure-devops), o remoto do push, o
# branch base e o modo (draft, ready ou auto); dev pr faz o push do branch e
# abre o PR. Cada chave do dev.conf prevalece sobre a da máquina (~/.dev/config,
# escolhida no dev claude install).
#
# O dev nunca aprova o próprio PR nem contorna proteção de branch ou política:
# no modo auto, se o provedor recusa o merge, o dev para e avisa.

PR_KEYS=(GIT_PROVIDER GIT_REMOTE GIT_BASE PR_MODE)
PR_PROVIDERS=(github azure)
PR_MODES=(draft ready auto)
PR_AZURE_LOGIN="az login --use-device-code --allow-no-subscriptions"

cmd_pr() {
  case "${1:-}" in
    setup)          shift; pr_setup "$@" ;;
    help|-h|--help) pr_help ;;
    *)              pr_create "$@" ;;
  esac
}

pr_help() {
  cat <<TXT

  ${C_BOLD}dev pr${C_RESET}  ${C_DIM}pull request do branch atual, no GitHub ou no Azure DevOps${C_RESET}

    pr --title <t> --body-file <f>   faz o push do branch e abre o PR para o base
    pr setup                         escolhe, em menus, provedor, remoto, base e modo
                                     e grava no dev.conf (detecta pelos remotos do git)
      --provider github|azure  --remote <nome>  --base <branch>  --mode draft|ready|auto
                                     gravam sem perguntar

  ${C_BOLD}Modos${C_RESET}
    draft   rascunho; você marca como pronto
    ready   pronto para revisão
    auto    pronto, espera o CI, faz o merge (merge commit), apaga o branch no remoto
            e no local, muda para o base e faz git pull --ff-only; se o provedor recusar
            o merge (proteção, revisão obrigatória, conflito), para e avisa

  ${C_DIM}Login: gh auth login (GitHub); $PR_AZURE_LOGIN (Azure DevOps).${C_RESET}
  ${C_DIM}Padrão da máquina: dev claude install. O dev.conf do projeto prevalece.${C_RESET}

TXT
}

# ------------------------------------------------------------------- chaves
# Valor de uma chave no dev.conf do projeto carregado.
pr_project_value() {
  local key="$1"
  [[ -n "${PROJECT_DIR:-}" && -f "$PROJECT_DIR/dev.conf" ]] || return 0
  # shellcheck disable=SC1091
  ( source "$PROJECT_DIR/dev.conf" >/dev/null 2>&1; printf '%s\n' "${!key:-}" )
}

# Valor de uma chave: o do dev.conf, senão o da máquina.
pr_conf() {
  local value
  value="$(pr_project_value "$1")"
  [[ -n "$value" ]] || value="$(config_get "$1")"
  printf '%s\n' "$value"
}

pr_in_list() {
  local needle="$1" item
  shift
  for item in "$@"; do [[ "$item" == "$needle" ]] && return 0; done
  return 1
}

# ------------------------------------------------------------------ remotos
pr_git() { git -C "$PROJECT_DIR" "$@"; }

# github, azure ou nada, pela URL de um remoto.
pr_provider_of_url() {
  case "$1" in
    *github.com[:/]*)                                  printf 'github\n' ;;
    *dev.azure.com/*|*ssh.dev.azure.com:*|*.visualstudio.com/*) printf 'azure\n' ;;
    *)                                                 printf '\n' ;;
  esac
}

pr_remote_url() { pr_git remote get-url "$1" 2>/dev/null || true; }

pr_remotes() { pr_git remote 2>/dev/null || true; }

# Remotos de um provedor, um por linha; o origin primeiro.
pr_remotes_of() {
  local provider="$1" remote list=()
  mapfile -t list < <(pr_remotes)
  for remote in origin "${list[@]}"; do
    pr_in_list "$remote" "${list[@]}" || continue
    [[ "$(pr_provider_of_url "$(pr_remote_url "$remote")")" == "$provider" ]] || continue
    printf '%s\n' "$remote"
  done | awk '!seen[$0]++'
}

# Provedores presentes nos remotos, sem repetir.
pr_detected_providers() {
  local remote
  for remote in $(pr_remotes); do
    pr_provider_of_url "$(pr_remote_url "$remote")"
  done | grep . | awk '!seen[$0]++' || true
}

# --------------------------------------------------------------- sugestões
pr_suggest_provider() {
  local value detected=()
  value="$(pr_project_value GIT_PROVIDER)"
  [[ -n "$value" ]] && { printf '%s\n' "$value"; return; }
  mapfile -t detected < <(pr_detected_providers)
  if (( ${#detected[@]} == 1 )); then
    printf '%s\n' "${detected[0]}"
    return
  fi
  value="$(config_get GIT_PROVIDER)"
  printf '%s\n' "${value:-github}"
}

pr_suggest_remote() {
  local provider="$1" value
  for value in "$(pr_project_value GIT_REMOTE)" "$(config_get GIT_REMOTE)"; do
    [[ -n "$value" ]] || continue
    [[ "$(pr_provider_of_url "$(pr_remote_url "$value")")" == "$provider" ]] && { printf '%s\n' "$value"; return; }
  done
  pr_remotes_of "$provider" | head -1
}

pr_suggest_base() {
  local remote="$1" value
  value="$(pr_project_value GIT_BASE)"
  [[ -n "$value" ]] || value="$(config_get GIT_BASE)"
  if [[ -z "$value" && -n "$remote" ]]; then
    value="$(pr_git symbolic-ref --quiet --short "refs/remotes/$remote/HEAD" 2>/dev/null || true)"
    value="${value#"$remote/"}"
  fi
  printf '%s\n' "${value:-main}"
}

pr_suggest_mode() {
  local value
  value="$(pr_conf PR_MODE)"
  printf '%s\n' "${value:-draft}"
}

# -------------------------------------------------------------------- setup
pr_setup() {
  local provider="" remote="" base="" mode=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --provider) provider="${2:-}"; shift ;;
      --remote)   remote="${2:-}"; shift ;;
      --base)     base="${2:-}"; shift ;;
      --mode)     mode="${2:-}"; shift ;;
      --provider=*) provider="${1#*=}" ;;
      --remote=*)   remote="${1#*=}" ;;
      --base=*)     base="${1#*=}" ;;
      --mode=*)     mode="${1#*=}" ;;
      *) die "opção desconhecida: $1 — veja: $DEV pr --help" ;;
    esac
    shift
  done

  require_project
  pr_git rev-parse --git-dir >/dev/null 2>&1 || die "o projeto não é um repositório git: $PROJECT_DIR"
  [[ -n "$(pr_remotes)" ]] || die "o repositório não tem remoto — acrescente um com: git remote add origin <url>"

  local interactive=0
  [[ -t 0 ]] && interactive=1

  step "PULL REQUESTS DE $PROJECT_NAME"
  pr_setup_show_remotes

  if [[ -z "$provider" ]]; then
    provider="$(pr_suggest_provider)"
    if (( interactive )); then
      provider="$(choose_current "provedor dos pull requests" "$provider" \
        "github     GitHub, pelo gh" "azure      Azure DevOps, pelo az")" || die "nada foi gravado"
    fi
  fi
  pr_in_list "$provider" "${PR_PROVIDERS[@]}" || die "provedor desconhecido: $provider — use github ou azure"

  if [[ -z "$remote" ]]; then
    remote="$(pr_suggest_remote "$provider")"
    local candidates=()
    mapfile -t candidates < <(pr_remotes_of "$provider")
    [[ -n "${candidates[0]:-}" ]] || die "nenhum remoto do $provider neste repositório — confira com: git remote -v"
    if (( interactive && ${#candidates[@]} > 1 )); then
      local options=() name
      for name in "${candidates[@]}"; do
        options+=("$name $(pr_remote_url "$name")")
      done
      remote="$(choose_current "remoto do push" "$remote" "${options[@]}")" || die "nada foi gravado"
    fi
  fi
  pr_setup_check_remote "$provider" "$remote"

  if [[ -z "$base" ]]; then
    base="$(pr_suggest_base "$remote")"
    if (( interactive )); then
      base="$(ask "branch base dos pull requests" "$base")" || die "nada foi gravado"
    fi
  fi
  [[ -n "$base" && "$base" != *" "* ]] || die "branch base inválido: '$base'"

  if [[ -z "$mode" ]]; then
    mode="$(pr_suggest_mode)"
    if (( interactive )); then
      mode="$(choose_current "modo do pull request" "$mode" \
        "draft      rascunho; você marca como pronto" \
        "ready      pronto para revisão" \
        "auto       pronto, espera o CI, faz o merge e atualiza o base local")" || die "nada foi gravado"
    fi
  fi
  pr_in_list "$mode" "${PR_MODES[@]}" || die "modo desconhecido: $mode — use draft, ready ou auto"

  local file="$PROJECT_DIR/dev.conf"
  project_conf_set "$file" GIT_PROVIDER "$provider"
  project_conf_set "$file" GIT_REMOTE "$remote"
  project_conf_set "$file" GIT_BASE "$base"
  project_conf_set "$file" PR_MODE "$mode"
  blank
  ok "dev.conf: GIT_PROVIDER=$provider GIT_REMOTE=$remote GIT_BASE=$base PR_MODE=$mode"
  hint "o dev.conf vai para o git: o time recebe a mesma escolha"
  pr_tool_hint "$provider"
  blank
}

pr_setup_show_remotes() {
  local remote provider
  for remote in $(pr_remotes); do
    provider="$(pr_provider_of_url "$(pr_remote_url "$remote")")"
    info "$(printf '%-10s %-8s %s' "$remote" "${provider:--}" "$(pr_remote_url "$remote")")"
  done
}

pr_setup_check_remote() {
  local provider="$1" remote="$2" url remotes=()
  mapfile -t remotes < <(pr_remotes)
  pr_in_list "$remote" "${remotes[@]}" || die "o remoto '$remote' não existe — confira com: git remote -v"
  url="$(pr_remote_url "$remote")"
  [[ "$(pr_provider_of_url "$url")" == "$provider" ]] \
    || die "o remoto '$remote' ($url) não é do $provider"
}

# Aviso, sem parar, quando a ferramenta do provedor falta ou está sem login.
pr_tool_hint() {
  local problem
  problem="$(pr_tool_problem "$1")" || true
  [[ -n "$problem" ]] && warn "$problem"
  return 0
}

# A falta da ferramenta do provedor ou do login, com o comando que resolve;
# nada quando está pronta.
pr_tool_problem() {
  case "$1" in
    github)
      has gh || { printf 'falta o gh — instale com: %s claude install --component gh\n' "$DEV"; return 1; }
      gh auth status </dev/null >/dev/null 2>&1 \
        || { printf 'o gh está sem login — faça o login no terminal: gh auth login\n'; return 1; } ;;
    azure)
      has az || { printf 'falta o az — instale com: %s claude install --component az\n' "$DEV"; return 1; }
      az extension show --name azure-devops </dev/null >/dev/null 2>&1 \
        || { printf 'falta a extensão azure-devops do az — instale com: %s claude install --component az\n' "$DEV"; return 1; }
      [[ -n "${AZURE_DEVOPS_EXT_PAT:-}" ]] || az account show </dev/null >/dev/null 2>&1 \
        || { printf 'o az está sem login — faça o login no terminal: %s\n' "$PR_AZURE_LOGIN"; return 1; } ;;
  esac
  return 0
}

# ------------------------------------------------------------------- create
pr_create() {
  require_project
  die "dev pr: em construção"
}
