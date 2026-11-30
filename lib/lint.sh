#!/usr/bin/env bash
# dev lint: os linters que a aplicação do projeto já usa, com saída curta.
#
# Cada receita declara os linters que reconhece no projeto e sabe rodá-los:
#
#   recipe_lint_tools <alvo>                  um linter configurado por linha
#   recipe_lint <linter> <alvo> [arquivos…]   roda o linter; sem arquivos, o alvo inteiro
#   recipe_lint_hint                          como configurar um linter, quando não há nenhum
#   recipe_lint_prepare <linter> <alvo>       (opcional) instala o que o linter precisa
#
# Quando o projeto não traz o próprio PHP_CodeSniffer, o dev fornece o padrão
# da aplicação (moodle-cs, WPCS) em ~/.dev/runtime/lint, na versão fixada em
# versions.sh, instalado no primeiro uso: projetos já criados não precisam de
# nada, e o núcleo da aplicação não é alterado.
#
# O alvo é um diretório absoluto (um plugin, um tema) ou o projeto inteiro.
# Os arquivos chegam relativos à raiz do projeto, só os .php que existem.
#
# A saída de cada linter vai para ~/.dev/gate/<projeto>/; na tela fica uma
# linha por linter e, quando ele falha, só o fim da saída. O agente lê o
# suficiente para corrigir sem gastar contexto com o relatório inteiro.

# shellcheck source=lib/project.sh
source "$DEV_ROOT/lib/project.sh"

GATE_TAIL_LINES=40

gate_log_dir() { printf '%s\n' "$DEV_HOME/gate/$PROJECT_NAME"; }

# Roda um comando com a saída num arquivo e mostra uma linha. Na falha, o fim
# da saída e o caminho do arquivo completo.
#   gate_quiet <rótulo> <arquivo> <comando…>
# Com GATE_EXPECT_TESTS, falha também quando a ferramenta não rodou teste.
gate_quiet() {
  local label="$1" name="$2" log rc=0 summary
  shift 2
  mkdir -p "$(gate_log_dir)"
  log="$(gate_log_dir)/$name.log"
  # Sem terminal: uma pergunta da ferramenta não fica esperando, invisível.
  "$@" </dev/null >"$log" 2>&1 || rc=$?
  summary="$(gate_summary "$log")"
  if (( rc == 0 )) && [[ -n "${GATE_EXPECT_TESTS:-}" ]] && gate_ran_nothing "$log"; then
    bad "$label: nenhum teste executado"
    hint "a suíte não achou teste no alvo ou no --filter; saída em ${log/#"$HOME"/\~}"
    return 1
  fi
  if (( rc == 0 )); then
    ok "$label${summary:+  $summary}"
    return 0
  fi
  bad "$label falhou (código $rc)${summary:+  $summary}"
  sed 's/\x1b\[[0-9;]*[A-Za-z]//g' "$log" | grep -v '^[[:space:]]*$' \
    | tail -n "$GATE_TAIL_LINES" | sed 's/^/     /' || true
  hint "saída completa em ${log/#"$HOME"/\~}"
  return "$rc"
}

# A ferramenta terminou sem rodar teste nenhum (PHPUnit, Pest, Behat): algumas
# saem com código 0 assim, e o gate não pode aprovar o que não testou.
gate_ran_nothing() {
  sed 's/\x1b\[[0-9;]*[A-Za-z]//g' "$1" 2>/dev/null \
    | grep -qE '^[[:space:]]*(No tests executed!|(INFO[[:space:]]+)?No tests found|No scenarios$)'
}

# A linha de resumo que as ferramentas imprimem no fim: PHPUnit, Pest,
# Playwright, Behat, Pint e PHP_CodeSniffer.
gate_summary() {
  sed 's/\x1b\[[0-9;]*[A-Za-z]//g' "$1" 2>/dev/null \
    | grep -E '^[[:space:]]*(OK \(|Tests:|Tests: [0-9]|FAILURES!|ERRORS!|[0-9]+ (passed|failed)|[0-9]+ scenarios?|FOUND [0-9]+ ERROR|A TOTAL OF [0-9]+|\[OK\]|\[ERROR\]|PASS +[0-9]+ files?|FAIL +[0-9]+ files?)' \
    | tail -n 1 | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//; s/[[:space:]]{2,}/ /g' || true
}

# ------------------------------------------- padrões de código do próprio dev
# Um padrão por pasta, com o PHP_CodeSniffer fixado junto: subir uma versão
# cria uma pasta nova e a antiga deixa de ser usada.
lint_cs_package() {
  case "$1" in
    moodle)    printf 'moodlehq/moodle-cs:%s\n' "$MOODLE_CS_VERSION" ;;
    wordpress) printf 'wp-coding-standards/wpcs:%s\n' "$WPCS_VERSION" ;;
    *)         return 1 ;;
  esac
}

lint_cs_title() {
  case "$1" in
    moodle)    printf 'moodle-cs %s\n' "$MOODLE_CS_VERSION" ;;
    wordpress) printf 'WPCS %s\n' "$WPCS_VERSION" ;;
  esac
}

lint_cs_dir() {
  local package
  package="$(lint_cs_package "$1")" || return 1
  package="${package##*/}"
  printf '%s\n' "$DEV_RUNTIME/lint/${package/:/-}-phpcs-$PHPCS_VERSION"
}

lint_cs_bin() { printf '%s\n' "$(lint_cs_dir "$1")/vendor/bin/phpcs"; }

lint_cs_installed() { [[ -x "$(lint_cs_bin "$1")" ]]; }

# O phpcbf corrige o que o padrão sabe corrigir. Sai com 1 quando corrigiu
# tudo, o que para o dev é sucesso; com 2, sobrou o que só uma pessoa resolve.
#   lint_phpcbf <pasta> <phpcbf> [argumentos…]
lint_phpcbf() {
  local dir="$1" bin="$2" rc=0
  shift 2
  ( cd "$dir" && "$bin" -q --no-colors "$@" ) || rc=$?
  (( rc <= 1 ))
}

# O instalador de padrões do PHP_CodeSniffer é um plugin do Composer: ele
# registra o padrão no phpcs da pasta, e por isso precisa estar liberado.
lint_cs_install() {
  local standard="$1" dir
  lint_cs_installed "$standard" && return 0
  dir="$(lint_cs_dir "$standard")"
  mkdir -p "$dir"
  printf '{ "config": { "allow-plugins": { "dealerdirect/phpcodesniffer-composer-installer": true } } }\n' \
    > "$dir/composer.json"
  if ! with_progress "instalando o $(lint_cs_title "$standard") com o PHP_CodeSniffer $PHPCS_VERSION (uma vez por máquina)" \
      env COMPOSER_NO_INTERACTION=1 composer require --no-interaction --no-progress --working-dir="$dir" \
      "$(lint_cs_package "$standard")" "squizlabs/php_codesniffer:$PHPCS_VERSION"; then
    rm -rf "$dir"
    return 1
  fi
  lint_cs_installed "$standard"
}

# ------------------------------------------------------------ arquivos alterados
# O ramo principal do repositório: o do origin, senão main ou master.
gate_base_branch() {
  local ref
  ref="$(git -C "$PROJECT_DIR" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)"
  [[ -n "$ref" ]] && { printf '%s\n' "$ref"; return 0; }
  for ref in main master origin/main origin/master; do
    git -C "$PROJECT_DIR" rev-parse -q --verify "$ref^{commit}" >/dev/null 2>&1 \
      && { printf '%s\n' "$ref"; return 0; }
  done
  return 1
}

gate_git() { git -C "$PROJECT_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; }

# Arquivos .php alterados, relativos à raiz do projeto, dentro do alvo.
#   gate_changed_files <alvo> changed       o que ainda não entrou num commit
#   gate_changed_files <alvo> since <ref>   o que mudou desde o ponto em que o ramo saiu de <ref>
gate_changed_files() {
  local target="$1" mode="$2" ref="${3:-}" base prefix="" file
  if [[ "$mode" == since ]]; then
    base="$(git -C "$PROJECT_DIR" merge-base HEAD "$ref" 2>/dev/null)" || return 1
  else
    base=HEAD
    git -C "$PROJECT_DIR" rev-parse -q --verify HEAD >/dev/null 2>&1 \
      || base="$(git -C "$PROJECT_DIR" hash-object -t tree /dev/null)"
  fi
  [[ "$target" != "$PROJECT_DIR" ]] && prefix="${target#"$PROJECT_DIR"/}/"
  {
    git -C "$PROJECT_DIR" diff --name-only --relative "$base" -- 2>/dev/null || true
    git -C "$PROJECT_DIR" ls-files --others --exclude-standard 2>/dev/null || true
  } | sort -u | while IFS= read -r file; do
    [[ "$file" == *.php && -f "$PROJECT_DIR/$file" ]] || continue
    [[ -z "$prefix" || "$file" == "$prefix"* ]] || continue
    printf '%s\n' "$file"
  done
}

# Um diretório dado pelo usuário, relativo a onde ele chamou o comando.
gate_resolve_target() {
  local target="${1:-}" caller="${GATE_CALLER_DIR:-$PWD}"
  if [[ -z "$target" ]]; then
    printf '%s\n' "$PROJECT_DIR"
    return 0
  fi
  [[ "$target" == /* ]] || target="$caller/$target"
  [[ -d "$target" ]] || die "o alvo não é um diretório: $1"
  target="$(cd "$target" && pwd)"
  [[ "$target" == "$PROJECT_DIR" || "$target" == "$PROJECT_DIR"/* ]] \
    || die "o alvo fica fora do projeto: $1"
  printf '%s\n' "$target"
}

# O plugin instalado é anterior ao lint e ao gate: sem as funções novas, o
# gate do Moodle rodaria a suíte inteira, que leva horas.
gate_require_recipe() {
  local hook="$1"
  [[ -n "$PROJECT_APP" ]] || return 0
  declare -F "$hook" >/dev/null && return 0
  grep -q "^$hook()" "$DEV_ROOT/plugins/$PROJECT_APP/recipe.sh" 2>/dev/null || return 0
  plugin_outdated "$PROJECT_APP" || return 0
  die "o plugin $PROJECT_APP instalado é anterior ao ${DEV_COMMAND:-dev gate} — atualize com: $DEV plugin update $PROJECT_APP"
}

# ----------------------------------------------------------------- comando
cmd_lint() {
  local mode=all ref="" target=""
  GATE_CALLER_DIR="$PWD"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help|help) lint_usage; return 0 ;;
      --changed) mode=changed ;;
      --fix)     export LINT_FIX=1 ;;
      --since)   mode=since; ref="${2:-}"; [[ -n "$ref" ]] || die "uso: ${DEV_COMMAND:-$DEV lint} --since <ref>"; shift ;;
      --since=*) mode=since; ref="${1#--since=}" ;;
      -*)        die "opção desconhecida: $1 ($(lint_usage_line))" ;;
      *)         [[ -z "$target" ]] || die "$(lint_usage_line)"; target="$1" ;;
    esac
    shift
  done
  require_project
  [[ -n "$PROJECT_APP" ]] && load_recipe "$PROJECT_APP"
  gate_require_recipe recipe_lint_tools
  project_environment
  cd "$PROJECT_DIR" || exit 1
  target="$(gate_resolve_target "$target")"
  step "LINT  $PROJECT_NAME"
  local rc=0
  lint_run "$target" "$mode" "$ref" || rc=$?
  blank
  return "$rc"
}

lint_usage_line() {
  printf 'uso: %s [--changed|--since <ref>] [--fix] [alvo]\n' "${DEV_COMMAND:-$DEV lint}"
}

lint_usage() {
  cat <<TXT

  ${C_BOLD}dev lint${C_RESET}  ${C_DIM}os linters que a aplicação deste projeto usa${C_RESET}

    lint                  o projeto inteiro
    lint <alvo>           só um diretório (um plugin, um tema)
    lint --changed        só os arquivos que ainda não entraram num commit
    lint --since <ref>    só o que mudou desde que o ramo saiu de <ref> (main, por exemplo)
    lint --fix            corrige o que o linter sabe corrigir (phpcbf, Pint); combina com os de cima

TXT
}

# Roda os linters do alvo. 0 passou ou não há o que checar, 1 algum falhou.
#   lint_run <alvo> <all|changed|since> [ref]
lint_run() {
  local target="$1" mode="$2" ref="${3:-}" tools=() files=() tool rc=0 scope
  if declare -F recipe_lint_tools >/dev/null; then
    mapfile -t tools < <(recipe_lint_tools "$target")
  fi
  if (( ${#tools[@]} == 0 )); then
    warn "lint: nenhum linter configurado em ${PROJECT_APP:-este projeto}"
    declare -F recipe_lint_hint >/dev/null && hint "$(recipe_lint_hint)"
    return 0
  fi
  if [[ "$mode" != all ]] && ! gate_git; then
    info "lint: o projeto não está num repositório git; checando o alvo inteiro"
    mode=all
  fi
  if [[ "$mode" == since ]] && ! git -C "$PROJECT_DIR" merge-base HEAD "$ref" >/dev/null 2>&1; then
    bad "lint: não achei o ponto em que este ramo saiu de $ref"
    return 1
  fi
  case "$mode" in
    changed)
      mapfile -t files < <(gate_changed_files "$target" changed)
      scope="${#files[@]} arquivo(s) alterado(s)" ;;
    since)
      mapfile -t files < <(gate_changed_files "$target" since "$ref")
      scope="${#files[@]} arquivo(s) desde $ref" ;;
    *)
      scope="${target#"$PROJECT_DIR"}"; scope="${scope#/}"; scope="${scope:-projeto inteiro}" ;;
  esac
  if [[ "$mode" != all ]] && (( ${#files[@]} == 0 )); then
    ok "lint: nenhum arquivo PHP alterado"
    return 0
  fi
  for tool in "${tools[@]}"; do
    if declare -F recipe_lint_prepare >/dev/null && ! recipe_lint_prepare "$tool" "$target"; then
      bad "lint $tool: não consegui instalar o que ele precisa"
      rc=1
      continue
    fi
    gate_quiet "lint $tool${LINT_FIX:+ --fix}  ($scope)" "lint-$tool" recipe_lint "$tool" "$target" "${files[@]}" || rc=1
  done
  return "$rc"
}
