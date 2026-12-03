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
# Limite da descrição de um pull request no Azure DevOps, em caracteres.
PR_AZURE_DESCRIPTION_MAX=4000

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

# A URL gravada do remoto, sem a troca do url.<base>.insteadOf.
pr_remote_url() { pr_git config --get "remote.$1.url" 2>/dev/null || true; }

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
  [[ "$provider" == azure ]] && pr_select_az
  pr_tool_hint "$provider"
  blank
}

# Projeto no Azure DevOps com o az já instalado: o az entra na seleção do dev
# claude, como um az que já existia, para o status e o doctor o acompanharem.
# Sem o az, nada é marcado; o aviso da ferramenta diz como instalar.
pr_select_az() {
  has az || return 0
  (
    # shellcheck source=lib/claude.sh
    source "$DEV_ROOT/lib/claude.sh"
    claude_selected az && exit 0
    claude_recorded az || { claude_state_record az existing; claude_state_set az preexisting 1; }
    claude_selection_add az
    ok "az marcado nas ferramentas do dev: o dev claude status passa a conferi-lo"
  )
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
  local title="" body_file=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --title)       title="${2:-}"; shift ;;
      --body-file)   body_file="${2:-}"; shift ;;
      --title=*)     title="${1#*=}" ;;
      --body-file=*) body_file="${1#*=}" ;;
      *) die "opção desconhecida: $1 — veja: $DEV pr --help" ;;
    esac
    shift
  done

  require_project
  [[ -n "$title" ]] || die "falta o título: $DEV pr --title <título> --body-file <arquivo>"
  [[ -n "$body_file" && -f "$body_file" ]] || die "falta o arquivo do corpo: --body-file <arquivo>"
  pr_git rev-parse --git-dir >/dev/null 2>&1 || die "o projeto não é um repositório git: $PROJECT_DIR"

  local key missing=()
  PR_PROVIDER="$(pr_conf GIT_PROVIDER)"
  PR_REMOTE="$(pr_conf GIT_REMOTE)"
  PR_BASE="$(pr_conf GIT_BASE)"
  PR_MODE="$(pr_conf PR_MODE)"
  for key in "${PR_KEYS[@]}"; do
    case "$key" in
      GIT_PROVIDER) [[ -n "$PR_PROVIDER" ]] || missing+=("$key") ;;
      GIT_REMOTE)   [[ -n "$PR_REMOTE" ]] || missing+=("$key") ;;
      GIT_BASE)     [[ -n "$PR_BASE" ]] || missing+=("$key") ;;
      PR_MODE)      [[ -n "$PR_MODE" ]] || missing+=("$key") ;;
    esac
  done
  (( ${#missing[@]} == 0 )) || die "faltam ${missing[*]} no dev.conf e no padrão da máquina — rode: $DEV pr setup"
  pr_in_list "$PR_PROVIDER" "${PR_PROVIDERS[@]}" || die "GIT_PROVIDER desconhecido: $PR_PROVIDER — rode: $DEV pr setup"
  pr_in_list "$PR_MODE" "${PR_MODES[@]}" || die "PR_MODE desconhecido: $PR_MODE — rode: $DEV pr setup"
  pr_setup_check_remote "$PR_PROVIDER" "$PR_REMOTE"

  local problem
  problem="$(pr_tool_problem "$PR_PROVIDER")" || die "$problem"

  PR_BRANCH="$(pr_git branch --show-current)"
  [[ -n "$PR_BRANCH" ]] || die "o HEAD não está num branch — mude para o branch da feature"
  [[ "$PR_BRANCH" != "$PR_BASE" ]] || die "você está no branch base ($PR_BASE) — o PR sai de um branch de feature"
  [[ -z "$(pr_git status --porcelain)" ]] || die "há mudanças sem commit — faça o commit antes do PR"

  "pr_${PR_PROVIDER}_target"

  step "PULL REQUEST $PR_BRANCH → $PR_BASE ($PR_PROVIDER, $PR_MODE)"
  pr_git push -u "$PR_REMOTE" "$PR_BRANCH" </dev/null >/dev/null 2>&1 \
    || die "o push para $PR_REMOTE falhou — rode: git push -u $PR_REMOTE $PR_BRANCH"
  ok "push de $PR_BRANCH para $PR_REMOTE"

  local url
  url="$("pr_${PR_PROVIDER}_find")"
  if [[ -n "$url" ]]; then
    ok "o pull request já estava aberto: $url"
  else
    url="$("pr_${PR_PROVIDER}_create" "$title" "$body_file")" || die "o $PR_PROVIDER não abriu o pull request"
    ok "pull request aberto: $url"
  fi
  PR_URL="$url"
  PR_ID="${url##*/}"

  if [[ "$PR_MODE" == auto ]]; then
    pr_auto
  fi
  blank
}

# ------------------------------------------------------------------- GitHub
# owner/repo do remoto, para o gh não escolher outro repositório.
pr_github_target() {
  local url
  url="$(pr_remote_url "$PR_REMOTE")"
  url="${url%.git}"
  url="${url%/}"
  PR_GITHUB_REPO="${url#*github.com[:/]}"
  [[ "$PR_GITHUB_REPO" == */* ]] || die "não reconheci o repositório do GitHub em $url"
}

pr_github_find() {
  gh pr list --repo "$PR_GITHUB_REPO" --head "$PR_BRANCH" --base "$PR_BASE" --state open \
    --json url --jq '.[0].url // empty' </dev/null 2>/dev/null || true
}

pr_github_create() {
  local title="$1" body_file="$2" args=() out
  args=(pr create --repo "$PR_GITHUB_REPO" --base "$PR_BASE" --head "$PR_BRANCH" --title "$title" --body-file "$body_file")
  [[ "$PR_MODE" == draft ]] && args+=(--draft)
  out="$(gh "${args[@]}" </dev/null 2>&1)" || { printf '%s\n' "$out" | tail -5 | sed 's/^/     /' >&2; return 1; }
  printf '%s\n' "$out" | grep -Eo 'https://[^[:space:]]+' | tail -1
}

# ------------------------------------------------------------- Azure DevOps
# Organização, projeto e repositório tirados do remoto e passados explícitos ao
# az, sem depender do az devops configure:
#   https://dev.azure.com/<org>/<projeto>/_git/<repo>
#   git@ssh.dev.azure.com:v3/<org>/<projeto>/<repo>
#   https://<org>.visualstudio.com/<projeto>/_git/<repo>
pr_azure_target() {
  local url path org project repo
  url="$(pr_remote_url "$PR_REMOTE")"
  url="${url%/}"
  case "$url" in
    *ssh.dev.azure.com:v3/*)
      path="${url#*ssh.dev.azure.com:v3/}"
      IFS=/ read -r org project repo <<<"$path" ;;
    *dev.azure.com/*)
      path="${url#*dev.azure.com/}"
      org="${path%%/*}"; path="${path#*/}"
      project="${path%%/_git/*}"; repo="${path#*/_git/}" ;;
    *.visualstudio.com/*)
      org="${url#*://}"; org="${org#*@}"; org="${org%%.visualstudio.com*}"
      path="${url#*.visualstudio.com/}"
      project="${path%%/_git/*}"; repo="${path#*/_git/}" ;;
  esac
  repo="${repo%.git}"
  [[ -n "${org:-}" && -n "${project:-}" && -n "${repo:-}" ]] \
    || die "não reconheci organização, projeto e repositório do Azure DevOps em $url"
  PR_AZURE_ORG="https://dev.azure.com/$org"
  PR_AZURE_PROJECT="$(pr_url_decode "$project")"
  PR_AZURE_REPO="$(pr_url_decode "$repo")"
  PR_AZURE_WEB="https://dev.azure.com/$org/$project/_git/$repo"
}

pr_url_decode() { printf '%b\n' "${1//%/\\x}"; }

pr_az() {
  az "$@" --org "$PR_AZURE_ORG" --only-show-errors </dev/null
}

pr_azure_find() {
  local id
  id="$(pr_az repos pr list --project "$PR_AZURE_PROJECT" --repository "$PR_AZURE_REPO" \
    --source-branch "$PR_BRANCH" --target-branch "$PR_BASE" --status active \
    --query '[0].pullRequestId' -o tsv 2>/dev/null || true)"
  [[ -n "$id" ]] || return 0
  printf '%s/pullrequest/%s\n' "$PR_AZURE_WEB" "$id"
}

pr_azure_create() {
  local title="$1" body_file="$2" body id args=() draft=false
  body="$(cat "$body_file")"
  if (( ${#body} > PR_AZURE_DESCRIPTION_MAX )); then
    body="${body:0:PR_AZURE_DESCRIPTION_MAX}"
    warn "o corpo passou de $PR_AZURE_DESCRIPTION_MAX caracteres, o limite do Azure DevOps: foi cortado" >&2
  fi
  [[ "$PR_MODE" == draft ]] && draft=true
  args=(repos pr create --project "$PR_AZURE_PROJECT" --repository "$PR_AZURE_REPO"
    --source-branch "$PR_BRANCH" --target-branch "$PR_BASE" --title "$title"
    --description "$body" --draft "$draft" --query pullRequestId -o tsv)
  id="$(pr_az "${args[@]}" 2>"$DEV_TMP/az-create.err")" || {
    tail -5 "$DEV_TMP/az-create.err" | sed 's/^/     /' >&2 || true
    return 1
  }
  [[ -n "$id" ]] || return 1
  printf '%s/pullrequest/%s\n' "$PR_AZURE_WEB" "$id"
}

# --------------------------------------------------------------------- auto
# Espera do CI em minutos (PR_WAIT no dev.conf ou na máquina) e intervalo das
# consultas ao Azure DevOps em segundos. DEV_PR_SETTLE dá ao provedor um tempo
# para registrar os checks do PR recém-aberto.
PR_WAIT_DEFAULT=30
PR_POLL="${DEV_PR_POLL:-15}"
PR_SETTLE="${DEV_PR_SETTLE:-10}"

pr_auto() {
  local wait
  wait="$(pr_conf PR_WAIT)"
  [[ "$wait" =~ ^[0-9]+$ ]] || wait="$PR_WAIT_DEFAULT"
  PR_DEADLINE=$(( $(date +%s) + wait * 60 ))
  (( PR_SETTLE > 0 )) && sleep "$PR_SETTLE"

  info "esperando o CI (até $wait minutos)"
  "pr_${PR_PROVIDER}_wait" || pr_auto_stop "o CI não passou"
  ok "CI em dia"
  "pr_${PR_PROVIDER}_merge" || pr_auto_stop "o $PR_PROVIDER recusou o merge"
  ok "merge de $PR_BRANCH em $PR_BASE"
  pr_auto_local
}

# Parada do modo auto: o PR fica aberto e o branch local também.
pr_auto_stop() {
  bad "$1 — o pull request continua aberto: $PR_URL"
  hint "o dev não contorna proteção nem política; resolva no $PR_PROVIDER e faça o merge por lá"
  exit 1
}

pr_time_left() { (( $(date +%s) < PR_DEADLINE )); }

# Base atualizado e branch da feature apagado no remoto e no local.
pr_auto_local() {
  pr_git push "$PR_REMOTE" --delete "$PR_BRANCH" </dev/null >/dev/null 2>&1 || true
  pr_git fetch -q "$PR_REMOTE" "$PR_BASE" </dev/null 2>/dev/null \
    || { warn "não consegui buscar $PR_REMOTE/$PR_BASE — atualize à mão: git switch $PR_BASE && git pull --ff-only"; return 0; }
  if pr_git rev-parse --verify -q "refs/heads/$PR_BASE" >/dev/null; then
    pr_git switch -q "$PR_BASE" && pr_git merge -q --ff-only "$PR_REMOTE/$PR_BASE" </dev/null >/dev/null \
      || { warn "o $PR_BASE local não avançou sem merge — confira com: git status"; return 0; }
  else
    pr_git switch -q -c "$PR_BASE" --track "$PR_REMOTE/$PR_BASE" || return 0
  fi
  ok "no $PR_BASE, atualizado com $PR_REMOTE (git pull --ff-only)"
  if pr_git branch -q -d "$PR_BRANCH" 2>/dev/null; then
    ok "branch $PR_BRANCH apagado no remoto e no local"
  else
    warn "o branch local $PR_BRANCH ficou: o git não o vê no $PR_BASE — apague com: git branch -D $PR_BRANCH"
  fi
}

pr_github_wait() {
  local out rc=0 left
  # timeout 0 não tem limite: o mínimo é 1 segundo.
  left=$(( PR_DEADLINE - $(date +%s) ))
  (( left > 0 )) || left=1
  out="$(timeout "$left" \
    gh pr checks "$PR_ID" --repo "$PR_GITHUB_REPO" --watch --fail-fast </dev/null 2>&1)" || rc=$?
  (( rc == 0 )) && return 0
  [[ "$out" == *"no checks reported"* ]] && return 0
  (( rc == 124 )) && { bad "o CI não terminou no tempo de espera"; return 1; }
  printf '%s\n' "$out" | tail -8 | sed 's/^/     /' >&2
  return 1
}

pr_github_merge() {
  local out
  out="$(gh pr merge "$PR_ID" --repo "$PR_GITHUB_REPO" --merge </dev/null 2>&1)" && return 0
  printf '%s\n' "$out" | tail -5 | sed 's/^/     /' >&2
  return 1
}

# Avaliações das políticas do PR: status<TAB>tipo<TAB>bloqueante.
pr_azure_policies() {
  pr_az repos pr policy list --id "$PR_ID" \
    --query '[].[status, configuration.type.displayName, configuration.isBlocking]' -o tsv 2>/dev/null || true
}

pr_azure_wait() {
  local status type blocking pending
  while true; do
    pending=0
    while IFS=$'\t' read -r status type blocking; do
      [[ -n "$status" && "${blocking,,}" == true ]] || continue
      case "$status" in
        approved|notApplicable) ;;
        rejected|broken)
          bad "a política \"$type\" recusou o PR"
          return 1 ;;
        *)
          if [[ "${type,,}" == *reviewer* ]]; then
            bad "a política \"$type\" exige a aprovação de alguém; o dev não aprova o próprio PR"
            return 1
          fi
          pending=1 ;;
      esac
    done < <(pr_azure_policies)
    (( pending )) || return 0
    pr_time_left || { bad "o CI não terminou no tempo de espera"; return 1; }
    sleep "$PR_POLL"
  done
}

pr_azure_merge() {
  local out status merge
  out="$(pr_az repos pr update --id "$PR_ID" --status completed --squash false \
    --delete-source-branch true --query status -o tsv 2>&1)" \
    || { printf '%s\n' "$out" | tail -5 | sed 's/^/     /' >&2; return 1; }
  while true; do
    IFS=$'\t' read -r status merge < <(pr_az repos pr show --id "$PR_ID" \
      --query '[status, mergeStatus]' -o tsv 2>/dev/null || true)
    [[ "$status" == completed ]] && return 0
    case "$merge" in
      conflicts|failure|rejectedByPolicy)
        bad "merge recusado pelo Azure DevOps: $merge"
        return 1 ;;
    esac
    pr_time_left || { bad "o merge não terminou no tempo de espera"; return 1; }
    sleep "$PR_POLL"
  done
}
