#!/usr/bin/env bash
# Claude Code da máquina. O "dev claude" instala, confere, atualiza e remove um
# conjunto pequeno de ferramentas de IA na configuração global do usuário
# (~/.claude), cada uma pelo mecanismo oficial dela. Nada é gerado nos projetos.
#
#   dev          plugin do próprio dev: /dev:status, /dev:doctor, /dev:help
#   impeccable   skill de UI, instalada sem o hook de design
#   rtk          binário fixado com sha256 e o hook oficial (rtk init -g)
#   caveman      só as skills de voz e dois hooks do dev que ligam o modo em toda sessão e subagente
#   context7     documentação atualizada (plugin oficial, MCP hospedado, login OAuth)
#   playwright   servidor MCP fixado, com o Chrome for Testing do dev
#   gh           GitHub CLI pelo repositório apt oficial; o login é manual
#   az           Azure CLI pelo apt da Microsoft, com a extensão azure-devops; o login é manual
#
# Cada componente fica em lib/claude/<id>.sh e responde às funções
# claude_<id>_title, _check, _plan, _install, _update e _remove. O _check
# preenche CHECK_STATE (ok, missing, outdated, broken, action ou warn),
# CHECK_DETAIL e CHECK_HINT sem mudar nada.
#
# O estado fica em ~/.dev/claude: o que o dev instalou (state/), os backups
# (backups/, lib/claude_backup.sh) e o log das operações (log/claude.log).
# Antes de mudar o ~/.claude, o dev faz backup; sem backup, nada muda.

CLAUDE_HOME="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
if [[ -n "${CLAUDE_CONFIG_DIR:-}" ]]; then
  CLAUDE_JSON="$CLAUDE_CONFIG_DIR/.claude.json"
else
  CLAUDE_JSON="$HOME/.claude.json"
fi
CLAUDE_SETTINGS="$CLAUDE_HOME/settings.json"

DEV_CLAUDE="$DEV_HOME/claude"
CLAUDE_LOG="$DEV_CLAUDE/log/claude.log"

CLAUDE_COMPONENTS=(dev impeccable rtk caveman context7 playwright gh az)

# O que todo dev claude instala e o que o usuário marca no install. A seleção
# fica em ~/.dev/claude/selection, um componente por linha.
CLAUDE_REQUIRED=(dev playwright gh)
CLAUDE_OPTIONAL=(impeccable rtk caveman context7 az)
CLAUDE_SELECTION="$DEV_CLAUDE/selection"

# Plugins que o dev já instalou e deixou de oferecer: o install os tira, se
# foram instalados pelo dev. id do componente antigo:plugin.
CLAUDE_RETIRED=("mattpocock:mattpocock-skills@claude-plugins-official")
CLAUDE_OFFICIAL_MARKETPLACE="claude-plugins-official"
CLAUDE_OFFICIAL_SOURCE="anthropics/claude-plugins-official"

# Componentes que rodam pelo Node do dev (npx ou npm).
CLAUDE_NODE_COMPONENTS=(impeccable caveman playwright)

CHECK_STATE=""
CHECK_DETAIL=""
CHECK_HINT=""

CLAUDE_PLAN=0
CLAUDE_YES=0
CLAUDE_RESET="ask"
CLAUDE_SELECTED=()
CLAUDE_EXPLICIT=0
CLAUDE_ALL=0
CLAUDE_PENDING_SELECTION=()
# Padrão do PR da máquina escolhido no install, gravado em ~/.dev/config depois
# da confirmação: chave=valor.
CLAUDE_PENDING_PR=()

# shellcheck source=lib/claude_backup.sh
source "$DEV_ROOT/lib/claude_backup.sh"
# shellcheck source=lib/claude_project.sh
source "$DEV_ROOT/lib/claude_project.sh"
# shellcheck source=lib/claude_versions.sh
source "$DEV_ROOT/lib/claude_versions.sh"
for claude_component_file in "$DEV_ROOT"/lib/claude/*.sh; do
  # shellcheck source=/dev/null
  source "$claude_component_file"
done
unset claude_component_file

claude_usage() {
  printf 'uso: %s install | status | doctor | update | upgrade | outdated | repair | backup | restore [id] | reset | uninstall | init | clean\n' \
    "${DEV_COMMAND:-$DEV claude}"
}

cmd_claude() {
  local subcmd="${1:-status}"; shift || true
  case "$subcmd" in
    install)          claude_install "$@" ;;
    status)           claude_status "$@" ;;
    doctor)           claude_doctor "$@" ;;
    update)           claude_update "$@" ;;
    upgrade)          claude_upgrade "$@" ;;
    outdated)         claude_outdated "$@" ;;
    repair)           claude_repair "$@" ;;
    backup)           claude_backup_cmd "$@" ;;
    backups)          claude_backup_list ;;
    restore)          claude_restore "$@" ;;
    reset)            claude_reset_cmd "$@" ;;
    uninstall|remove) claude_uninstall "$@" ;;
    clean)            claude_clean_cmd "$@" ;;
    init)             claude_init_cmd "$@" ;;
    mcp)              claude_mcp_serve "$@" ;;
    help|-h|--help)   claude_help ;;
    *)                die "$(claude_usage)" ;;
  esac
}

claude_help() {
  cat <<TXT

  ${C_BOLD}dev claude${C_RESET}  ${C_DIM}ferramentas de IA do Claude Code, na configuração global do usuário${C_RESET}

    install             instala os componentes (--plan mostra e não instala)
      --component a,b   só esses componentes, que entram na seleção: ${CLAUDE_COMPONENTS[*]}
      --all             todos os componentes
      --reset           antes de instalar, tira o que veio de outras instalações
      --no-reset        não pergunta sobre o reset
      --yes             confirma sem perguntar (obrigatório sem terminal)
    status              o que está instalado, sem mudar nada
    doctor              diagnóstico completo, com os comandos de correção
    update              aplica as versões fixadas e atualiza os plugins
    outdated            versão fixada x última publicada de cada ferramenta, sem mudar nada
    upgrade [id[@v]]    troca a versão fixada no versions.sh e instala; sem @v, a última;
                        sem id, todos os instalados (--plan mostra; o commit fica com você)
    repair              reinstala só o que está quebrado
    backup              backup das configurações do Claude Code
    restore [id]        lista os backups ou restaura um deles
    reset               tira plugins, MCPs, skills, hooks e instruções de outras instalações
      --only a,b        só esses tipos: ${CLAUDE_RESET_KINDS[*]}
    uninstall           remove os componentes do dev (--component escolhe quais)

  ${C_BOLD}No projeto${C_RESET} ${C_DIM}(os comandos acima valem para a máquina inteira)${C_RESET}
    init                prepara este projeto: abre o Claude Code em cada passo que falta
                        (/init e /impeccable init) e confere o resultado
      --no-impeccable   projeto sem telas: pula o /impeccable init (--impeccable volta a perguntar)
    clean               só no projeto da pasta atual: tira o que o antigo dev agent gerou nele
      --keep-impeccable mantém a cópia do Impeccable do projeto
      --all             leva este projeto ao zero: toda a IA dele, inclusive as sessões e a memória
                        que o Claude Code guarda dele; a configuração global e os outros projetos ficam

  ${C_DIM}Login nunca é apagado. Sessões, memória e histórico só saem com o clean --all, do projeto.${C_RESET}
  ${C_DIM}Estado e backups em ~/.dev/claude.${C_RESET}

TXT
}

# ------------------------------------------------------------------- opções
claude_component_known() {
  local id="$1" known
  for known in "${CLAUDE_COMPONENTS[@]}"; do
    [[ "$known" == "$id" ]] && return 0
  done
  return 1
}

claude_select() {
  local list="$1" id ids=()
  IFS=',' read -ra ids <<<"$list"
  for id in "${ids[@]}"; do
    id="${id// /}"
    [[ -n "$id" ]] || continue
    claude_component_known "$id" \
      || die "componente desconhecido: $id — os componentes são: ${CLAUDE_COMPONENTS[*]}"
    line_in "$id" < <(printf '%s\n' "${CLAUDE_SELECTED[@]}") || CLAUDE_SELECTED+=("$id")
  done
}

claude_options() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --plan|-n|--dry-run) CLAUDE_PLAN=1 ;;
      --yes|-y)            CLAUDE_YES=1 ;;
      --reset)             CLAUDE_RESET="yes" ;;
      --no-reset)          CLAUDE_RESET="no" ;;
      --component|-c)
        [[ -n "${2:-}" ]] || die "--component pede uma lista: ${CLAUDE_COMPONENTS[*]}"
        claude_select "$2"; shift ;;
      --component=*)       claude_select "${1#*=}" ;;
      --all)               CLAUDE_ALL=1 ;;
      *)                   die "opção desconhecida: $1" ;;
    esac
    shift
  done
  if (( CLAUDE_ALL )); then
    CLAUDE_SELECTED=("${CLAUDE_COMPONENTS[@]}")
    CLAUDE_EXPLICIT=1
  elif (( ${#CLAUDE_SELECTED[@]} )); then
    CLAUDE_EXPLICIT=1
  else
    mapfile -t CLAUDE_SELECTED < <(claude_selection)
  fi
  return 0
}

# ------------------------------------------------------------------ seleção
claude_required() { line_in "$1" < <(printf '%s\n' "${CLAUDE_REQUIRED[@]}"); }

# Componentes selecionados, na ordem de CLAUDE_COMPONENTS: os obrigatórios e os
# opcionais gravados. Sem seleção gravada (instalação de antes da seleção), os
# opcionais que o dev já instalou.
claude_selection() {
  local id saved=()
  [[ -f "$CLAUDE_SELECTION" ]] && mapfile -t saved < "$CLAUDE_SELECTION"
  for id in "${CLAUDE_COMPONENTS[@]}"; do
    if claude_required "$id"; then
      printf '%s\n' "$id"
    elif [[ -f "$CLAUDE_SELECTION" ]]; then
      if line_in "$id" < <(printf '%s\n' "${saved[@]}"); then printf '%s\n' "$id"; fi
    elif claude_recorded "$id"; then
      printf '%s\n' "$id"
    fi
  done
  return 0
}

claude_selected() { line_in "$1" < <(claude_selection); }

# Grava a seleção: os obrigatórios entram sempre. A simulação não grava.
claude_selection_write() {
  (( CLAUDE_PLAN )) && return 0
  local id tmp
  mkdir -p "$DEV_CLAUDE"
  tmp="$(mktemp -p "$DEV_TMP")"
  for id in "${CLAUDE_COMPONENTS[@]}"; do
    if claude_required "$id" || line_in "$id" < <(printf '%s\n' "$@"); then
      printf '%s\n' "$id"
    fi
  done > "$tmp"
  mv "$tmp" "$CLAUDE_SELECTION"
}

# Uma linha sobre cada opcional, para o menu do install.
claude_about() {
  case "$1" in
    impeccable) printf 'design de telas, componentes e estilo\n' ;;
    rtk)        printf 'encurta a saída dos comandos para gastar menos tokens\n' ;;
    caveman)    printf 'respostas curtas em toda sessão\n' ;;
    context7)   printf 'documentação atual de bibliotecas e frameworks\n' ;;
    az)         printf 'Azure DevOps: pull requests pelo dev pr\n' ;;
    *)          printf '\n' ;;
  esac
}

# Menu do install: os obrigatórios fixos e os opcionais para marcar, com a
# seleção atual marcada. Troca o CLAUDE_SELECTED pela escolha.
claude_selection_menu() {
  local id current=() options=() marked=() picked=() line
  mapfile -t current < <(claude_selection)
  step "COMPONENTES"
  info "obrigatórios: ${CLAUDE_REQUIRED[*]}"
  for id in "${CLAUDE_OPTIONAL[@]}"; do
    line="$(printf '%-11s %s' "$id" "$(claude_about "$id")")"
    options+=("$line")
    line_in "$id" < <(printf '%s\n' "${current[@]}") && marked+=("$line")
  done
  mapfile -t picked < <(choose_many "opcionais: marque os que quer usar" \
    "$(printf '%s\n' "${marked[@]}")" "${options[@]}")
  CLAUDE_SELECTED=()
  for id in "${CLAUDE_COMPONENTS[@]}"; do
    if claude_required "$id"; then
      CLAUDE_SELECTED+=("$id")
      continue
    fi
    for line in "${picked[@]}"; do
      [[ "${line%% *}" == "$id" ]] && CLAUDE_SELECTED+=("$id")
    done
  done
  return 0
}

# Padrão do PR da máquina: provedor, remoto, base e modo, com o atual como
# resposta padrão. O dev.conf do projeto prevalece (dev pr setup).
claude_pr_defaults_menu() {
  local provider remote base mode current
  step "PULL REQUESTS"
  info "padrão da máquina para o dev pr; cada projeto muda o dele com: $DEV pr setup"
  current="$(config_get GIT_PROVIDER)"
  provider="$(claude_choose_first "provedor dos pull requests" "${current:-github}" \
    "github     GitHub, pelo gh" "azure      Azure DevOps, pelo az")" || return 0
  current="$(config_get GIT_REMOTE)"
  remote="$(ask "remoto do push" "${current:-origin}")" || return 0
  current="$(config_get GIT_BASE)"
  base="$(ask "branch base dos pull requests" "${current:-main}")" || return 0
  current="$(config_get PR_MODE)"
  mode="$(claude_choose_first "modo do pull request" "${current:-draft}" \
    "draft      rascunho; você marca como pronto" \
    "ready      pronto para revisão" \
    "auto       pronto, espera o CI, faz o merge e atualiza o base local")" || return 0
  CLAUDE_PENDING_PR=("GIT_PROVIDER=$provider" "GIT_REMOTE=$remote" "GIT_BASE=$base" "PR_MODE=$mode")
  if [[ "$provider" == azure ]] && ! line_in az < <(printf '%s\n' "${CLAUDE_SELECTED[@]}"); then
    CLAUDE_SELECTED+=(az)
    info "az selecionado: o Azure DevOps precisa dele"
  fi
  return 0
}

# choose com a opção atual em primeiro, marcada; imprime a primeira palavra da
# escolhida.
claude_choose_first() {
  local text="$1" current="$2" option first=() rest=() picked
  shift 2
  for option in "$@"; do
    if [[ "${option%% *}" == "$current" ]]; then
      first+=("$option (atual)")
    else
      rest+=("$option")
    fi
  done
  picked="$(choose "$text" "${first[@]}" "${rest[@]}")" || return 1
  printf '%s\n' "${picked%% *}"
}

claude_pr_defaults_write() {
  (( CLAUDE_PLAN )) && return 0
  local pair
  for pair in "${CLAUDE_PENDING_PR[@]}"; do
    config_set "${pair%%=*}" "${pair#*=}"
  done
  (( ${#CLAUDE_PENDING_PR[@]} )) && ok "padrão do PR da máquina em ${DEV_CONFIG/#$HOME/\~}"
  return 0
}

claude_selection_add() {
  local current=()
  mapfile -t current < <(claude_selection)
  claude_selection_write "${current[@]}" "$@"
}

claude_selection_remove() {
  local current=() kept=() id
  mapfile -t current < <(claude_selection)
  for id in "${current[@]}"; do
    line_in "$id" < <(printf '%s\n' "$@") || kept+=("$id")
  done
  claude_selection_write "${kept[@]}"
}

# Confirmação das operações que mudam a máquina. Sem terminal, só com --yes:
# o dev nunca presume consentimento.
claude_confirm() {
  (( CLAUDE_YES )) && return 0
  [[ -t 0 ]] || die "sem terminal para confirmar — repita com --yes"
  confirm "$1" s
}

# ---------------------------------------------------------------- utilitários
line_in() {
  local needle="$1" line
  while IFS= read -r line; do
    [[ "$line" == "$needle" ]] && return 0
  done
  return 1
}

claude_log() {
  mkdir -p "$(dirname "$CLAUDE_LOG")"
  printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$CLAUDE_LOG"
}

# Roda um comando externo sem terminal, guarda a saída no log e mostra só o fim
# dela quando falha. O log registra o comando e a saída, nunca o conteúdo dos
# arquivos de configuração.
claude_exec() {
  local text="$1" out rc=0
  shift
  out="$(mktemp -p "$DEV_TMP")"
  claude_log "exec: $text: $*"
  "$@" >"$out" 2>&1 </dev/null || rc=$?
  {
    printf -- '--- %s (saída %s)\n' "$text" "$rc"
    cat "$out"
  } >> "$CLAUDE_LOG"
  if (( rc == 0 )); then
    ok "$text"
  else
    bad "$text falhou"
    tail -15 "$out" | sed 's/^/     /' || true
    hint "saída completa em $CLAUDE_LOG"
  fi
  rm -f "$out"
  return "$rc"
}

# Edita um JSON pelo jq sem truncar o arquivo quando o jq falha.
json_edit() {
  local file="$1" filter="$2" tmp
  shift 2
  [[ -f "$file" ]] || return 0
  tmp="$(mktemp "$file.XXXXXX")"
  if ! jq "$@" "$filter" "$file" > "$tmp"; then
    rm -f "$tmp"
    bad "não consegui editar $file — o arquivo ficou como estava"
    return 1
  fi
  chmod --reference="$file" "$tmp" 2>/dev/null || true
  mv "$tmp" "$file"
}

# A simulação (--plan) não grava nada, nem o lock.
claude_lock() {
  (( CLAUDE_PLAN )) && return 0
  mkdir -p "$DEV_CLAUDE"
  exec 9>"$DEV_CLAUDE/lock"
  flock -n 9 || die "outra operação do dev claude está em andamento"
}

claude_require() {
  has jq || die "falta o jq — instale com: sudo apt install jq"
  has claude || {
    bad "o Claude Code não está instalado"
    hint "instale pelo método oficial: https://docs.anthropic.com/en/docs/claude-code/setup"
    hint "depois rode de novo: $DEV claude install"
    exit 1
  }
}

# O Claude Code reescreve o ~/.claude.json enquanto roda.
claude_warn_running() {
  if pgrep -u "$(id -u)" -x claude >/dev/null 2>&1; then
    warn "há uma sessão do Claude Code aberta — feche-a antes, para ela não regravar o que mudar"
  fi
  return 0
}

# ---------------------------------------------------------------------- estado
# Um arquivo por componente em ~/.dev/claude/state, com linhas chave=valor:
# method (como foi instalado), version, installed_at, preexisting=1 quando o
# binário já existia antes do dev (o dev nunca o apaga) e skills/plugin/mcp com
# o que o componente pôs no Claude Code.
claude_state_file() { printf '%s\n' "$DEV_CLAUDE/state/$1"; }

claude_recorded() { [[ -f "$(claude_state_file "$1")" ]]; }

claude_state_get() {
  local file
  file="$(claude_state_file "$1")"
  [[ -f "$file" ]] || return 0
  sed -n "s/^$2=//p" "$file" | tail -1 || true
}

claude_state_set() {
  local id="$1" key="$2" value="$3" file tmp
  file="$(claude_state_file "$id")"
  mkdir -p "$(dirname "$file")"
  tmp="$(mktemp -p "$DEV_TMP")"
  [[ -f "$file" ]] && { grep -v "^$key=" "$file" > "$tmp" || true; }
  printf '%s=%s\n' "$key" "$value" >> "$tmp"
  mv "$tmp" "$file"
}

claude_state_record() {
  local id="$1" method="$2" version="${3:-}"
  claude_state_set "$id" method "$method"
  claude_state_set "$id" installed_at "$(date '+%F %T')"
  [[ -n "$version" ]] && claude_state_set "$id" version "$version"
  return 0
}

claude_state_clear() { rm -f "$(claude_state_file "$1")"; }

# Nomes que pertencem ao dev, para o reset preservar.
claude_owned_skills() {
  local id
  for id in "${CLAUDE_COMPONENTS[@]}"; do
    claude_recorded "$id" || continue
    claude_state_get "$id" skills | tr ' ' '\n' | grep . || true
  done
}

claude_owned_agents() {
  local id
  for id in "${CLAUDE_COMPONENTS[@]}"; do
    claude_recorded "$id" || continue
    claude_state_get "$id" agents | tr ' ' '\n' | grep . || true
  done
}

claude_owned_plugins() {
  local id
  for id in "${CLAUDE_COMPONENTS[@]}"; do
    claude_recorded "$id" || continue
    claude_state_get "$id" plugin
  done | grep . || true
}

claude_owned_mcps() {
  local id
  for id in "${CLAUDE_COMPONENTS[@]}"; do
    claude_recorded "$id" || continue
    claude_state_get "$id" mcp
  done | grep . || true
}

claude_owned_hooks() {
  claude_recorded rtk && printf '%s\n' "$RTK_HOOK_COMMAND"
  if claude_recorded caveman; then
    claude_caveman_hook_command SessionStart
    claude_caveman_hook_command SubagentStart
  fi
  return 0
}

# ------------------------------------------------------- consultas ao Claude
claude_version() { claude --version 2>/dev/null | awk '{print $1}' || true; }

# A lista de plugins custa uma chamada ao Claude Code; fica guardada até a
# próxima mudança.
claude_plugins_json() {
  local cache="$DEV_TMP/claude-plugins.json"
  if [[ ! -s "$cache" ]]; then
    claude plugin list --json </dev/null > "$cache" 2>/dev/null || true
    jq -e 'type == "array"' "$cache" >/dev/null 2>&1 || printf '[]\n' > "$cache"
  fi
  cat "$cache"
}

claude_marketplaces_json() {
  local cache="$DEV_TMP/claude-marketplaces.json"
  if [[ ! -s "$cache" ]]; then
    claude plugin marketplace list --json </dev/null > "$cache" 2>/dev/null || true
    jq -e 'type == "array"' "$cache" >/dev/null 2>&1 || printf '[]\n' > "$cache"
  fi
  cat "$cache"
}

claude_forget() { rm -f "$DEV_TMP/claude-plugins.json" "$DEV_TMP/claude-marketplaces.json"; }

claude_plugin_installed() {
  claude_plugins_json | jq -e --arg id "$1" 'any(.[]; .id == $id)' >/dev/null 2>&1
}

claude_plugin_field() {
  claude_plugins_json | jq -r --arg id "$1" --arg f "$2" \
    'first(.[] | select(.id == $id) | .[$f] // empty) | tostring' 2>/dev/null || true
}

# Plugins instalados no escopo do usuário, fora os embutidos no Claude Code.
claude_user_plugins() {
  claude_plugins_json | jq -r \
    '.[] | select((.scope // "user") == "user") | select(.id | endswith("@builtin") | not) | .id' \
    2>/dev/null || true
}

claude_marketplace_names() {
  claude_marketplaces_json | jq -r '.[].name' 2>/dev/null || true
}

claude_marketplace_ensure() {
  local name="$1" source="$2"
  line_in "$name" < <(claude_marketplace_names) && return 0
  claude_exec "marketplace $name" claude plugin marketplace add "$source" || return 1
  claude_forget
}

claude_plugin_install() {
  local id="$1"
  claude_plugin_installed "$id" && return 0
  claude_exec "plugin $id" claude plugin install "$id" --scope user || return 1
  claude_forget
}

claude_plugin_remove() {
  local id="$1"
  claude_plugin_installed "$id" || return 0
  claude_exec "remover o plugin $id" claude plugin uninstall "$id" --scope user || return 1
  claude_forget
}

# Servidores MCP do escopo do usuário ficam no ~/.claude.json; o dev só os lê
# por aqui e os muda pelo claude mcp.
claude_mcp_names() {
  [[ -f "$CLAUDE_JSON" ]] || return 0
  jq -r '.mcpServers // {} | keys[]' "$CLAUDE_JSON" 2>/dev/null || true
}

claude_mcp_has() { line_in "$1" < <(claude_mcp_names); }

claude_mcp_command() {
  [[ -f "$CLAUDE_JSON" ]] || return 0
  jq -r --arg n "$1" \
    '.mcpServers[$n] // {} | ([.command // .url // empty] + (.args // [])) | join(" ")' \
    "$CLAUDE_JSON" 2>/dev/null || true
}

# Comandos de hook registrados num settings.json, um por linha.
claude_hook_commands() {
  local file="${1:-$CLAUDE_SETTINGS}"
  [[ -f "$file" ]] || return 0
  jq -r '.hooks // {} | to_entries[] | .value[]? | (.hooks // [])[] | .command // empty' \
    "$file" 2>/dev/null || true
}

claude_hook_count() {
  local wanted="$1" count=0 line
  while IFS= read -r line; do
    [[ "$line" == "$wanted" ]] && count=$(( count + 1 ))
  done < <(claude_hook_commands)
  printf '%s\n' "$count"
}

claude_skill_dir() { printf '%s\n' "$CLAUDE_HOME/skills/$1"; }

claude_skill_present() { [[ -f "$(claude_skill_dir "$1")/SKILL.md" ]]; }

# ------------------------------------------------------------- Node do dev
claude_node_needed() {
  local id
  for id in "${CLAUDE_SELECTED[@]}"; do
    line_in "$id" < <(printf '%s\n' "${CLAUDE_NODE_COMPONENTS[@]}") && return 0
  done
  return 1
}

claude_node_ready() { node_bin >/dev/null 2>&1; }

claude_node_install() {
  # shellcheck source=lib/install.sh
  source "$DEV_ROOT/lib/install.sh"
  ensure_tree
  ( install_node ) || return 1
}

# npx do Node do dev, sem telemetria, num diretório vazio: nenhum instalador
# enxerga um projeto e grava nele.
claude_npx() {
  local node dir
  node="$(node_bin)" || { bad "o Node do dev não está instalado — rode: $DEV install"; return 1; }
  dir="$(scratch)"
  (
    cd "$dir" || exit 1
    export_node_env
    PATH="$(dirname "$node"):$PATH" DO_NOT_TRACK=1 DISABLE_TELEMETRY=1 \
      "$(dirname "$node")/npx" -y "$@"
  )
}

# ------------------------------------------------------------------ conferência
claude_check() {
  CHECK_STATE="missing"; CHECK_DETAIL=""; CHECK_HINT=""
  "claude_${1}_check" || true
}

claude_mark() {
  case "$1" in
    ok)              printf '%s✔%s' "$C_GREEN" "$C_RESET" ;;
    action)          printf '%s→%s' "$C_CYAN" "$C_RESET" ;;
    warn|outdated)   printf '%s▲%s' "$C_YELLOW" "$C_RESET" ;;
    broken|failed)   printf '%s✘%s' "$C_RED" "$C_RESET" ;;
    *)               printf '%s○%s' "$C_DIM" "$C_RESET" ;;
  esac
}

claude_check_line() {
  local id="$1"
  printf '  %s  %-12s %s\n' "$(claude_mark "$CHECK_STATE")" "$id" "${CHECK_DETAIL:-não instalado}"
}

# Componentes aposentados que o dev instalou e ainda estão no Claude Code, um
# por linha: id<TAB>plugin.
claude_retired_items() {
  local entry id plugin
  for entry in "${CLAUDE_RETIRED[@]}"; do
    id="${entry%%:*}"; plugin="${entry#*:}"
    claude_recorded "$id" || continue
    claude_plugin_installed "$plugin" && printf '%s\t%s\n' "$id" "$plugin"
  done
  return 0
}

# Tira os aposentados que o dev instalou; o estado deles sai junto.
claude_retired_apply() {
  local item id plugin
  for item in "$@"; do
    IFS=$'\t' read -r id plugin <<<"$item"
    claude_plugin_remove "$plugin" || return 1
    claude_state_clear "$id"
  done
  return 0
}

# Estado dos aposentados que não estão mais instalados: some sem barulho.
claude_retired_forget() {
  local entry id plugin
  for entry in "${CLAUDE_RETIRED[@]}"; do
    id="${entry%%:*}"; plugin="${entry#*:}"
    claude_recorded "$id" && ! claude_plugin_installed "$plugin" && claude_state_clear "$id"
  done
  return 0
}

# Última linha do status e do doctor: o único comando a rodar agora, ou que
# está tudo em dia. Recebe os estados conferidos, um por argumento.
claude_next_step() {
  local state work=0 manual=0
  for state in "$@"; do
    case "$state" in
      missing|outdated|broken) work=1 ;;
      action)                  manual=1 ;;
    esac
  done
  step "PRÓXIMO PASSO"
  if (( work )); then
    info "rode: $DEV claude install   (mostra o plano, pede confirmação e faz só o que falta)"
  elif (( manual )); then
    ok "tudo instalado; só faltam as ações manuais apontadas acima (logins), se ainda não fez"
  else
    ok "tudo em dia; nada a fazer"
  fi
  blank
}

# O que o install faz com cada estado.
claude_needs_work() { [[ "$CHECK_STATE" == missing || "$CHECK_STATE" == outdated || "$CHECK_STATE" == broken ]]; }

# --------------------------------------------------------------------- status
claude_status() {
  claude_options "$@"
  step "CLAUDE CODE"
  if ! has claude; then
    bad "o Claude Code não está instalado"
    hint "instale pelo método oficial: https://docs.anthropic.com/en/docs/claude-code/setup"
    return 1
  fi
  has jq || die "falta o jq — instale com: sudo apt install jq"
  label "versão" "$(claude_version)"
  label "configuração" "${CLAUDE_HOME/#$HOME/\~}"
  blank
  local id hints=() states=() listed=()
  mapfile -t listed < <(claude_listed)
  for id in "${listed[@]}"; do
    if ! line_in "$id" < <(printf '%s\n' "${CLAUDE_SELECTED[@]}"); then
      claude_unselected_line "$id"
      continue
    fi
    claude_check "$id"
    claude_check_line "$id"
    states+=("$CHECK_STATE")
    [[ -n "$CHECK_HINT" ]] && hints+=("$CHECK_HINT")
  done
  local item id plugin
  while IFS= read -r item; do
    [[ -n "$item" ]] || continue
    IFS=$'\t' read -r id plugin <<<"$item"
    printf '  %s  %-12s %s\n' "$(claude_mark outdated)" "$id" "saiu do dev; o install desinstala o $plugin"
    states+=(outdated)
  done < <(claude_retired_items)
  blank
  local text
  for text in "${hints[@]}"; do hint "$text"; done
  claude_next_step "${states[@]}"
  return 0
}

# --------------------------------------------------------------------- install
claude_install() {
  claude_options "$@"
  claude_require
  claude_lock

  if (( ! CLAUDE_EXPLICIT && ! CLAUDE_YES && ! CLAUDE_PLAN )) && [[ -t 0 ]]; then
    claude_selection_menu
    claude_pr_defaults_menu
  fi
  claude_pending_selection

  step "CLAUDE CODE $(claude_version)"
  local id todo=() hints=() drop=()
  mapfile -t drop < <(claude_unselected_installed)
  [[ -n "${drop[0]:-}" ]] || drop=()
  for id in "${CLAUDE_SELECTED[@]}"; do
    claude_check "$id"
    claude_check_line "$id"
    if claude_needs_work; then
      todo+=("$id")
    elif [[ -n "$CHECK_HINT" ]]; then
      hints+=("$CHECK_HINT")
    fi
  done

  local foreign=() do_reset=0
  mapfile -t foreign < <(claude_foreign_items)
  [[ -n "${foreign[0]:-}" ]] || foreign=()
  if (( ${#foreign[@]} )); then
    step "CONFIGURAÇÃO DE OUTRAS INSTALAÇÕES"
    claude_foreign_show "${foreign[@]}"
    case "$CLAUDE_RESET" in
      yes) do_reset=1 ;;
      no)  ;;
      ask)
        if (( CLAUDE_PLAN )); then
          hint "o --reset tiraria tudo isso antes de instalar (com backup)"
        elif [[ -t 0 ]] && (( ! CLAUDE_YES )); then
          confirm "resetar antes de instalar? (backup antes; login, sessões e histórico ficam)" n \
            && do_reset=1
        else
          hint "para tirar tudo isso: $DEV claude reset"
        fi ;;
    esac
  fi

  local node_missing=0
  if claude_node_needed && ! claude_node_ready; then
    node_missing=1
  fi

  local retired=()
  mapfile -t retired < <(claude_retired_items)
  [[ -n "${retired[0]:-}" ]] || retired=()
  (( CLAUDE_PLAN )) || claude_retired_forget

  if (( ${#todo[@]} == 0 && ! do_reset && ${#retired[@]} == 0 && ${#drop[@]} == 0 )); then
    blank
    ok "nada a instalar: os componentes escolhidos estão em dia"
    claude_install_selection
    claude_print_hints "${hints[@]}"
    return 0
  fi

  step "PLANO"
  (( do_reset )) && info "reset: tira os ${#foreign[@]} itens acima (backup antes)"
  local item
  for item in "${retired[@]}"; do
    info "${item%%$'\t'*}: saiu do dev; desinstala o ${item#*$'\t'}"
  done
  for id in "${drop[@]}"; do
    info "$id: desmarcado; remove o que o dev instalou"
  done
  (( node_missing )) && info "Node $NODE_VERSION do dev em ~/.dev/runtime/node (impeccable, caveman e playwright rodam nele)"
  for id in "${todo[@]}"; do
    claude_check "$id"
    "claude_${id}_plan"
  done
  hint "backup antes de mudar: ~/.dev/claude/backups"

  if (( CLAUDE_PLAN )); then
    blank
    info "apenas simulação (--plan); nada foi modificado"
    return 0
  fi
  blank
  claude_confirm "aplicar o plano?" || { info "nada foi modificado"; return 0; }
  claude_warn_running

  local rc=0
  claude_backup_create "install" >/dev/null || die "o backup falhou — nada foi modificado"
  (( do_reset )) && { claude_reset_apply "${foreign[@]}" || die "o reset falhou — veja $CLAUDE_LOG"; }
  if (( ${#retired[@]} )); then
    step "SAEM DO DEV"
    claude_retired_apply "${retired[@]}" || rc=1
  fi
  for id in "${drop[@]}"; do
    step "SAI: $("claude_${id}_title")"
    if ( "claude_${id}_remove" ); then claude_state_clear "$id"; else rc=1; fi
    claude_forget
  done

  if (( node_missing )); then
    step "NODE DO DEV"
    claude_node_install || warn "sem o Node do dev, impeccable, caveman e playwright não instalam"
  fi

  local results=()
  for id in "${CLAUDE_SELECTED[@]}"; do
    if ! line_in "$id" < <(printf '%s\n' "${todo[@]}"); then
      claude_check "$id"
      results+=("$id|$(claude_result_of_check already)|$CHECK_DETAIL|$CHECK_HINT")
      continue
    fi
    step "$("claude_${id}_title")"
    local applied=0
    ( "claude_${id}_install" ) && applied=1
    claude_forget
    claude_check "$id"
    if (( ! applied )); then
      results+=("$id|failed|$CHECK_DETAIL|veja $CLAUDE_LOG")
      rc=1
    else
      results+=("$id|$(claude_result_of_check installed)|$CHECK_DETAIL|$CHECK_HINT")
      [[ "$CHECK_STATE" == broken || "$CHECK_STATE" == missing ]] && rc=1
    fi
  done
  claude_install_selection
  claude_log "install: ${CLAUDE_SELECTED[*]} (saída $rc)"
  claude_report "${results[@]}"
  return "$rc"
}

# Opcionais que o dev instalou e o usuário desmarcou no menu: o install os tira.
# Com --component, nada sai.
claude_unselected_installed() {
  (( CLAUDE_EXPLICIT )) && return 0
  local id
  for id in "${CLAUDE_OPTIONAL[@]}"; do
    claude_recorded "$id" || continue
    line_in "$id" < <(printf '%s\n' "${CLAUDE_SELECTED[@]}") || printf '%s\n' "$id"
  done
  return 0
}

# Componentes que o status e o doctor mostram: os pedidos, ou todos, com os não
# selecionados marcados como tal.
claude_listed() {
  if (( CLAUDE_EXPLICIT )); then
    printf '%s\n' "${CLAUDE_SELECTED[@]}"
  else
    printf '%s\n' "${CLAUDE_COMPONENTS[@]}"
  fi
}

claude_unselected_line() {
  printf '  %s  %-12s %s\n' "$(claude_mark none)" "$1" "não selecionado · $DEV claude install para marcar"
}

# A seleção que o install grava: com --component, a atual mais os pedidos; sem
# ele, a escolhida. O bloco do CLAUDE.md já sai com ela.
claude_pending_selection() {
  local current=() id
  if (( CLAUDE_EXPLICIT )); then
    mapfile -t current < <(claude_selection)
    CLAUDE_PENDING_SELECTION=()
    for id in "${CLAUDE_COMPONENTS[@]}"; do
      if line_in "$id" < <(printf '%s\n' "${current[@]}" "${CLAUDE_SELECTED[@]}"); then
        CLAUDE_PENDING_SELECTION+=("$id")
      fi
    done
  else
    CLAUDE_PENDING_SELECTION=("${CLAUDE_SELECTED[@]}")
  fi
}

claude_install_selection() {
  claude_selection_write "${CLAUDE_PENDING_SELECTION[@]}"
  claude_dev_block_sync
  claude_pr_defaults_write
}

# Converte o estado conferido em resultado do relatório.
claude_result_of_check() {
  local fresh="$1"
  case "$CHECK_STATE" in
    ok)              printf '%s\n' "$fresh" ;;
    action)          printf 'action\n' ;;
    warn|outdated)   printf 'warn\n' ;;
    *)               printf 'failed\n' ;;
  esac
}

claude_report() {
  step "RESULTADO"
  local row id result detail next label_text mark hints=()
  for row in "$@"; do
    IFS='|' read -r id result detail next <<<"$row"
    case "$result" in
      installed) label_text="instalado";       mark="$(claude_mark ok)" ;;
      already)   label_text="já estava ok";    mark="$(claude_mark ok)" ;;
      action)    label_text="ação manual";     mark="$(claude_mark action)" ;;
      warn)      label_text="aviso";           mark="$(claude_mark warn)" ;;
      *)         label_text="falhou";          mark="$(claude_mark failed)" ;;
    esac
    printf '  %s  %-12s %s %s\n' "$mark" "$id" "$(claude_pad "$label_text" 13)" "$detail"
    [[ -n "$next" ]] && hints+=("$id: $next")
  done
  claude_print_hints "${hints[@]}"
  hint "reinicie o Claude Code para carregar as mudanças"
  blank
}

# Alinha pelo número de caracteres, não de bytes ("ação" tem acento).
claude_pad() {
  local text="$1" width="$2" fill
  fill=$(( width - ${#text} ))
  (( fill < 0 )) && fill=0
  printf '%s%*s' "$text" "$fill" ''
}

claude_print_hints() {
  (( $# )) || return 0
  blank
  local text
  for text in "$@"; do
    [[ -n "$text" ]] && hint "$text"
  done
  return 0
}

# --------------------------------------------------------------------- update
claude_update() {
  claude_options "$@"
  claude_require
  claude_lock
  step "ATUALIZAÇÃO"
  local id todo=()
  for id in "${CLAUDE_SELECTED[@]}"; do
    claude_recorded "$id" || continue
    claude_check "$id"
    claude_check_line "$id"
    todo+=("$id")
  done
  if (( ${#todo[@]} == 0 )); then
    info "nenhum componente instalado pelo dev — rode: $DEV claude install"
    return 0
  fi
  if (( CLAUDE_PLAN )); then
    blank
    info "atualizaria: ${todo[*]} (apenas simulação; nada foi modificado)"
    return 0
  fi
  blank
  claude_confirm "atualizar ${todo[*]}?" || { info "nada foi modificado"; return 0; }
  claude_backup_create "update" >/dev/null || die "o backup falhou — nada foi modificado"
  local rc=0 before
  for id in "${todo[@]}"; do
    step "$("claude_${id}_title")"
    claude_check "$id"
    before="$CHECK_DETAIL"
    if ( "claude_${id}_update" ); then
      claude_forget
      claude_check "$id"
      [[ "$before" != "$CHECK_DETAIL" ]] && info "antes: $before"
      info "agora: $CHECK_DETAIL"
    else
      rc=1
    fi
    claude_forget
  done
  blank
  hint "reinicie o Claude Code para carregar as mudanças"
  blank
  return "$rc"
}

# --------------------------------------------------------------------- repair
claude_repair() {
  claude_options "$@"
  claude_require
  claude_lock
  step "CONFERINDO"
  local id todo=()
  for id in "${CLAUDE_SELECTED[@]}"; do
    claude_recorded "$id" || continue
    claude_check "$id"
    claude_check_line "$id"
    [[ "$CHECK_STATE" == broken || "$CHECK_STATE" == missing ]] && todo+=("$id")
  done
  blank
  if (( ${#todo[@]} == 0 )); then
    ok "nada quebrado nos componentes do dev"
    return 0
  fi
  step "PLANO"
  for id in "${todo[@]}"; do
    claude_check "$id"
    "claude_${id}_plan"
  done
  if (( CLAUDE_PLAN )); then
    blank
    info "apenas simulação (--plan); nada foi modificado"
    return 0
  fi
  blank
  claude_confirm "reparar ${todo[*]}?" || { info "nada foi modificado"; return 0; }
  claude_backup_create "repair" >/dev/null || die "o backup falhou — nada foi modificado"
  local rc=0
  for id in "${todo[@]}"; do
    step "$("claude_${id}_title")"
    ( "claude_${id}_install" ) || rc=1
    claude_forget
  done
  blank
  return "$rc"
}

# ------------------------------------------------------------------ uninstall
claude_uninstall() {
  claude_options "$@"
  claude_require
  claude_lock
  # Sem --component, sai tudo o que o dev instalou, selecionado ou não.
  (( CLAUDE_EXPLICIT )) || CLAUDE_SELECTED=("${CLAUDE_COMPONENTS[@]}")
  local id todo=()
  for id in "${CLAUDE_SELECTED[@]}"; do
    claude_recorded "$id" && todo+=("$id")
  done
  step "REMOÇÃO"
  if (( ${#todo[@]} == 0 )); then
    info "nenhum componente instalado pelo dev"
    (( CLAUDE_PLAN )) || claude_uninstall_selection
    return 0
  fi
  for id in "${todo[@]}"; do
    info "$("claude_${id}_title")"
  done
  hint "binários que já existiam antes do dev (rtk, gh, az) ficam; os backups também"
  if (( CLAUDE_PLAN )); then
    blank
    info "apenas simulação (--plan); nada foi modificado"
    return 0
  fi
  blank
  claude_confirm "remover ${todo[*]}?" || { info "nada foi modificado"; return 0; }
  claude_warn_running
  claude_backup_create "uninstall" >/dev/null || die "o backup falhou — nada foi modificado"
  local rc=0
  for id in "${todo[@]}"; do
    if ( "claude_${id}_remove" ); then
      claude_state_clear "$id"
    else
      rc=1
    fi
    claude_forget
  done
  claude_uninstall_selection
  blank
  return "$rc"
}

# O uninstall de alguns componentes os tira da seleção; o de todos a apaga.
claude_uninstall_selection() {
  if (( CLAUDE_EXPLICIT && ! CLAUDE_ALL )); then
    claude_selection_remove "${CLAUDE_SELECTED[@]}"
    claude_dev_block_sync
  else
    rm -f "$CLAUDE_SELECTION"
  fi
}

# --------------------------------------------------------------------- doctor
claude_doctor() {
  claude_options "$@"
  local problems=0 actions=0

  step "SISTEMA"
  local os="" arch
  arch="$(uname -m)"
  [[ -r /etc/os-release ]] && os="$(. /etc/os-release && printf '%s' "${PRETTY_NAME:-}")"
  if is_wsl; then
    if [[ "$(uname -r)" == *WSL2* || -d /run/WSL ]]; then
      ok "WSL2  ${os:-Linux}  $arch"
    else
      bad "WSL1 não é suportado — converta com: wsl --set-version <distro> 2"
      problems=$(( problems + 1 ))
    fi
  else
    ok "Linux  ${os:-desconhecido}  $arch"
  fi
  case "$arch" in
    x86_64|aarch64) ;;
    *) warn "arquitetura $arch fora da matriz suportada (x86_64, aarch64)" ;;
  esac
  [[ "$(id -u)" == 0 ]] && { warn "rodando como root — o dev claude é feito para o seu usuário"; }

  step "FERRAMENTAS"
  local tool
  for tool in git curl jq unzip; do
    if has "$tool"; then
      ok "$(printf '%-10s %s' "$tool" "presente")"
    else
      bad "$(printf '%-10s %s' "$tool" "ausente — sudo apt install $tool")"
      problems=$(( problems + 1 ))
    fi
  done
  if has rg; then
    ok "$(printf '%-10s %s' "rg" "presente")"
  else
    info "$(printf '%-10s %s' "rg" "ausente (opcional; o Claude Code traz o próprio) — sudo apt install ripgrep")"
  fi
  local node
  if node="$(node_bin 2>/dev/null)"; then
    ok "$(printf '%-10s %s' "node" "$("$node" --version 2>/dev/null || true) (Node do dev)")"
  else
    warn "$(printf '%-10s %s' "node" "o Node do dev não está instalado — impeccable, caveman e playwright precisam dele")"
    hint "$DEV claude install instala só o Node; $DEV install instala o ambiente todo"
    actions=$(( actions + 1 ))
  fi
  if has bun; then
    ok "$(printf '%-10s %s' "bun" "$(bun --version 2>/dev/null || true) (opcional)")"
  else
    info "$(printf '%-10s %s' "bun" "ausente (opcional; nenhum componente depende dele)")"
  fi
  if has claude; then
    ok "$(printf '%-10s %s' "claude" "$(claude_version)")"
  else
    bad "$(printf '%-10s %s' "claude" "ausente — https://docs.anthropic.com/en/docs/claude-code/setup")"
    blank
    return 1
  fi
  has jq || { blank; return 1; }

  step "COMPONENTES"
  local id hints=() states=() listed=()
  mapfile -t listed < <(claude_listed)
  for id in "${listed[@]}"; do
    if ! line_in "$id" < <(printf '%s\n' "${CLAUDE_SELECTED[@]}"); then
      claude_unselected_line "$id"
      continue
    fi
    claude_check "$id"
    claude_check_line "$id"
    states+=("$CHECK_STATE")
    case "$CHECK_STATE" in
      broken)        problems=$(( problems + 1 )) ;;
      action|warn|outdated) actions=$(( actions + 1 )) ;;
    esac
    [[ -n "$CHECK_HINT" ]] && hints+=("$id: $CHECK_HINT")
  done
  local item retired_id retired_plugin
  while IFS= read -r item; do
    [[ -n "$item" ]] || continue
    IFS=$'\t' read -r retired_id retired_plugin <<<"$item"
    printf '  %s  %-12s %s\n' "$(claude_mark outdated)" "$retired_id" "saiu do dev; o install desinstala o $retired_plugin"
    states+=(outdated)
    actions=$(( actions + 1 ))
  done < <(claude_retired_items)
  claude_print_hints "${hints[@]}"

  step "CONFIGURAÇÃO"
  local foreign=()
  mapfile -t foreign < <(claude_foreign_items)
  [[ -n "${foreign[0]:-}" ]] || foreign=()
  if (( ${#foreign[@]} )); then
    warn "${#foreign[@]} item(ns) de outras instalações no Claude Code"
    claude_foreign_show "${foreign[@]}"
    hint "para tirar (com backup): $DEV claude reset"
  else
    ok "nada além do que o dev instalou"
  fi
  if [[ -f "$CLAUDE_SETTINGS" ]] && ! jq empty "$CLAUDE_SETTINGS" >/dev/null 2>&1; then
    bad "$CLAUDE_SETTINGS não é um JSON válido"
    problems=$(( problems + 1 ))
  fi
  claude_mcp_duplicates

  blank
  if (( problems )); then
    bad "$problems problema(s); $actions aviso(s) ou ação(ões) manual(is)"
  elif (( actions )); then
    warn "$actions aviso(s) ou ação(ões) manual(is)"
  fi
  claude_next_step "${states[@]}"
  (( problems == 0 ))
}

# Mesma ferramenta por dois caminhos aparece duas vezes para o modelo.
claude_mcp_duplicates() {
  local name plugin
  for name in context7 playwright; do
    plugin="$name@$CLAUDE_OFFICIAL_MARKETPLACE"
    if claude_mcp_has "$name" && claude_plugin_installed "$plugin"; then
      warn "$name aparece duas vezes: servidor MCP do usuário e plugin $plugin"
      hint "fique com um: $DEV claude reset tira o que não é do dev"
    fi
  done
  return 0
}

# -------------------------------------------------------------- servidor MCP
# "dev claude mcp playwright" é o comando que o Claude Code inicia. A saída
# padrão pertence ao protocolo MCP: nenhuma mensagem pode ir para ela.
claude_mcp_serve() {
  case "${1:-}" in
    playwright) claude_playwright_serve ;;
    *)          die "uso: $DEV claude mcp playwright" ;;
  esac
}
