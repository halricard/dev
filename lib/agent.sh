#!/usr/bin/env bash
# Claude Code no projeto. O "dev agent add" gera só a skill "dev" em
# .claude/skills/dev; cada ferramenta entra por uma flag com o nome dela:
#
#   --playwright  navegador restrito ao projeto   servidor dev-playwright (dev browser mcp)
#   --context7    documentação atualizada         servidor dev-context7   (dev context7 mcp)
#   --impeccable  direção de UI                   skill, pelo instalador oficial
#   --tlc         método spec-driven              skill do catálogo fixado, subagentes dev-* e bloco no CLAUDE.md
#   --all         todas as ferramentas e o TLC
#
# Issues e pull requests ficam com o gh, que o Claude Code usa sem gastar
# contexto com um servidor MCP. Os servidores do GitHub, do Figma e do Penpot
# saíram do dev; o "dev agent update" os tira dos projetos antigos.
#
# A skill descreve só as ferramentas que estão no projeto: o dev as detecta no
# .mcp.json e nas pastas de skill, então "dev agent update" acompanha o que
# foi instalado ou tirado depois.
#
# A chave do Context7 fica em ~/.dev/config, gravada com "dev agent key
# context7"; o dev a entrega ao servidor que inicia.
#
# O .claude/settings.json do projeto recebe as permissões dos comandos do dev
# (liberar os que só leem e testam, negar os destrutivos e as chamadas diretas
# a php, composer, mysql e wp) e, com o TLC, o modelo e o esforço da sessão
# principal. Com o TLC entram também os subagentes de lib/agent/agents, cada
# um com o modelo e o esforço da fase dele.

# shellcheck source=lib/browser.sh
source "$DEV_ROOT/lib/browser.sh"
# shellcheck source=lib/context7.sh
source "$DEV_ROOT/lib/context7.sh"

AGENT_MARKER="generated-by: dev agent"
AGENT_SKILL_DIR=".claude/skills/dev"
AGENT_TOOLS=(playwright context7 impeccable)
AGENT_METHODS=(tlc)
AGENT_AGENTS_DIR=".claude/agents"
AGENT_SETTINGS_MODEL="opus"
AGENT_SETTINGS_EFFORT="high"
AGENT_CLAUDE_BEGIN="<!-- >>> dev agent -->"
AGENT_CLAUDE_END="<!-- <<< dev agent -->"

agent_usage() {
  printf 'uso: %s add [--playwright] [--context7] [--impeccable] [--tlc] [--all] | remove | update | list | key\n' \
    "${DEV_COMMAND:-$DEV agent}"
}

cmd_agent() {
  local subcmd="${1:-list}"; shift || true
  case "$subcmd" in
    add)             agent_add "$@" ;;
    remove|rm)       agent_remove "$@" ;;
    update)          agent_update "$@" ;;
    list)            agent_list "$@" ;;
    key)             cmd_key "$@" ;;
    mcp)             agent_mcp_retired_serve "$@" ;;
    *)               die "$(agent_usage)" ;;
  esac
}

agent_skill_file() { printf '%s\n' "$PROJECT_DIR/$AGENT_SKILL_DIR/SKILL.md"; }

agent_installed() {
  local file
  file="$(agent_skill_file)"
  [[ -f "$file" ]] && grep -q "$AGENT_MARKER" "$file"
}

# ------------------------------------------------------ ferramentas e métodos
agent_tool_title() {
  case "$1" in
    playwright) printf 'Playwright\n' ;;
    context7)   printf 'Context7\n' ;;
    impeccable) printf 'impeccable\n' ;;
    tlc)        printf 'TLC Spec-Driven\n' ;;
    *)          return 1 ;;
  esac
}

# Nome da skill que o instalador oficial grava em .claude/skills.
agent_skill_name() {
  case "$1" in
    impeccable) printf 'impeccable\n' ;;
    tlc)        printf 'tlc-spec-driven\n' ;;
    *)          return 1 ;;
  esac
}

# A skill pode estar no projeto ou na instalação global do Claude Code.
agent_skill_present() {
  local name
  name="$(agent_skill_name "$1")" || return 1
  [[ -f "$PROJECT_DIR/.claude/skills/$name/SKILL.md" || -f "$HOME/.claude/skills/$name/SKILL.md" ]]
}

agent_tool_enabled() {
  case "$1" in
    playwright|context7) agent_mcp_installed "$1" ;;
    impeccable|tlc)      agent_skill_present "$1" ;;
    *)                   return 1 ;;
  esac
}

# Método spec-driven presente no projeto, se houver.
agent_method() {
  local method
  for method in "${AGENT_METHODS[@]}"; do
    agent_skill_present "$method" && { printf '%s\n' "$method"; return 0; }
  done
  return 1
}

# Os instaladores rodam sem perguntas, no diretório dado e sem terminal, e
# deixam a skill em <dir>/.claude/skills. O impeccable vem do instalador
# oficial na versão fixada; o TLC, do pacote do catálogo fixado em
# versions.sh, conferido pelo sha256.
agent_npx() {
  local dir="$1" node; shift
  node="$(node_bin)" || die "o Node do dev não está instalado — rode $DEV install"
  export_node_env
  env -C "$dir" PATH="$(dirname "$node"):$PATH" "$(dirname "$node")/npx" -y "$@" </dev/null
}

agent_install_tlc() {
  local dir="$1" tarball unpacked
  tarball="$(download \
    "https://registry.npmjs.org/@tech-leads-club/skills-catalog/-/skills-catalog-$TLC_CATALOG_VERSION.tgz" \
    "skills-catalog-$TLC_CATALOG_VERSION.tgz" "$TLC_CATALOG_SHA256")" || return 1
  unpacked="$dir/.catalog"
  mkdir -p "$unpacked" "$dir/.claude/skills"
  tar -xzf "$tarball" -C "$unpacked" "package/skills/(development)/tlc-spec-driven" || return 1
  mv "$unpacked/package/skills/(development)/tlc-spec-driven" "$dir/.claude/skills/tlc-spec-driven"
}

# De onde vem a skill, para a mensagem da instalação.
agent_skill_source() {
  case "$1" in
    tlc) printf 'catálogo do Tech Leads Club %s\n' "$TLC_CATALOG_VERSION" ;;
    *)   printf 'instalador oficial\n' ;;
  esac
}

# Sem hooks: o detector de design do impeccable rodaria a cada edição, em
# qualquer arquivo; a skill do dev diz quando usar cada comando.
agent_install_impeccable() {
  agent_npx "$1" "impeccable@$IMPECCABLE_VERSION" install -y --providers=claude --project --no-hooks
}

# Versão fixada pelo dev para a skill; vazia quando o dev não fixa.
agent_skill_pin() {
  case "$1" in
    impeccable) printf '%s\n' "$IMPECCABLE_VERSION" ;;
    tlc)        printf '%s\n' "$TLC_VERSION" ;;
    *)          printf '\n' ;;
  esac
}

# Versão da skill instalada no projeto, lida do cabeçalho do SKILL.md: no
# topo (impeccable) ou dentro de metadata (TLC).
agent_skill_version() {
  local name file
  name="$(agent_skill_name "$1")" || return 1
  file="$PROJECT_DIR/.claude/skills/$name/SKILL.md"
  [[ -f "$file" ]] || return 1
  awk 'NR == 1 && $0 != "---" { exit }
       NR > 1 && $0 == "---" { exit }
       /^[[:space:]]*version:/ {
         sub(/^[[:space:]]*version:[[:space:]]*/, ""); gsub(/["\047[:space:]]/, ""); print; exit
       }' "$file"
}

# A skill do projeto não está na versão que o dev fixa. Uma skill pessoal, em
# ~/.claude/skills, não é do projeto e fica como está.
agent_skill_outdated() {
  local pin
  pin="$(agent_skill_pin "$1")"
  [[ -n "$pin" ]] || return 1
  [[ -f "$PROJECT_DIR/.claude/skills/$(agent_skill_name "$1")/SKILL.md" ]] || return 1
  [[ "$(agent_skill_version "$1")" != "$pin" ]]
}

# Os instaladores procuram a raiz do projeto subindo até um .git; num projeto
# dentro de outro repositório (um ~/Code versionado, por exemplo), gravariam
# no repositório de fora, e também para outros agentes. Por isso rodam numa
# pasta temporária marcada como raiz, e só a skill e os subagentes que ela
# traz (.claude/agents) vêm para o projeto. Uma skill numa versão diferente da
# fixada é trocada inteira, com os subagentes dela.
agent_install_skill() {
  local tool="$1" title name stage target agent pin label
  title="$(agent_tool_title "$tool")"
  name="$(agent_skill_name "$tool")"
  pin="$(agent_skill_pin "$tool")"
  if [[ -n "$pin" ]]; then
    label="instalando o $title $pin ($(agent_skill_source "$tool"), versão fixada pelo dev)"
  else
    label="instalando o $title ($(agent_skill_source "$tool"), versão atual, não fixada pelo dev)"
  fi
  if agent_skill_outdated "$tool"; then
    label="atualizando o $title de $(agent_skill_version "$tool" || true) para $pin ($(agent_skill_source "$tool"))"
  elif agent_skill_present "$tool"; then
    ok "$title  já instalado"
    return 0
  fi
  stage="$(mktemp -d -p "${DEV_TMP:-/tmp}")"
  mkdir -p "$stage/.git"
  if ! with_progress "$label" "agent_install_$tool" "$stage"; then
    rm -rf "$stage"
    warn "o instalador do $title falhou"
    return 0
  fi
  if [[ -f "$stage/.claude/skills/$name/SKILL.md" ]]; then
    target="$PROJECT_DIR/.claude/skills/$name"
    mkdir -p "$(dirname "$target")"
    rm -rf "$target"
    cp -R "$stage/.claude/skills/$name" "$target"
    ok "$title  .claude/skills/$name"
    # Os subagentes da versão anterior saem: um que a nova não traz mais
    # ficaria órfão.
    rm -f "$PROJECT_DIR/.claude/agents/$name-"*.md
    for agent in "$stage"/.claude/agents/*.md; do
      [[ -f "$agent" ]] || continue
      mkdir -p "$PROJECT_DIR/.claude/agents"
      cp "$agent" "$PROJECT_DIR/.claude/agents/"
      ok "$title  .claude/agents/$(basename "$agent")"
    done
  else
    warn "o instalador do $title não gerou a skill $name — confira a instalação"
  fi
  rm -rf "$stage"
}

# ------------------------------------------------------------ geração da skill
agent_app_title() {
  local title=""
  if [[ -n "$PROJECT_APP" ]] && load_recipe "$PROJECT_APP"; then
    title="$(recipe_title 2>/dev/null || true)"
  fi
  printf '%s\n' "${title:-${PROJECT_APP:-PHP}}"
}

# Versão instalada da aplicação, lida dos arquivos do projeto pela receita.
agent_app_version() {
  local version=""
  if [[ -n "$PROJECT_APP" ]] && load_recipe "$PROJECT_APP" && declare -F recipe_version >/dev/null; then
    version="$(recipe_version "$PROJECT_DIR" 2>/dev/null || true)"
  fi
  if [[ -n "$version" ]]; then
    printf '`%s`\n' "$version"
  else
    printf 'not detected (check it in the code)\n'
  fi
}

agent_app_notes() {
  local file
  [[ -n "$PROJECT_APP" ]] || return 0
  for file in "$DEV_PLUGINS/installed/$PROJECT_APP/agent.md" "$DEV_ROOT/plugins/$PROJECT_APP/agent.md"; do
    [[ -f "$file" ]] && { cat "$file"; return 0; }
  done
  return 0
}

# Seção de trabalho em fases: o método e as ferramentas presentes no projeto.
agent_tools_section() {
  local method="" tool parts=()
  method="$(agent_method || true)"
  [[ -n "$method" ]] && parts+=("$(cat "$DEV_ROOT/lib/agent/methods/$method.md")")
  for tool in "${AGENT_TOOLS[@]}"; do
    agent_tool_enabled "$tool" && parts+=("$(cat "$DEV_ROOT/lib/agent/tools/$tool.md")")
  done
  (( ${#parts[@]} > 0 )) || return 0
  printf '## Feature work\n\n'
  printf 'Work on a feature in phases: context, specify, design, tasks, execute, verify and deliver. The tools below are set up for this project; use each one in the phases it names.\n\n'
  local part
  for part in "${parts[@]}"; do
    printf '%s\n\n' "$part"
  done
}

agent_render() {
  local text notes tools
  text="$(cat "$DEV_ROOT/lib/agent/skill.md")"
  notes="$(agent_app_notes)"
  tools="$(agent_tools_section)"
  [[ -n "$tools" ]] && tools+=$'\n\n'
  # As notas e as ferramentas entram primeiro: elas também usam os marcadores.
  text="${text//\{\{TOOLS\}\}/$tools}"
  text="${text//\{\{APP_NOTES\}\}/$notes}"
  text="${text//\{\{PROJECT\}\}/$PROJECT_NAME}"
  text="${text//\{\{APP_TITLE\}\}/$(agent_app_title)}"
  text="${text//\{\{APP_VERSION\}\}/$(agent_app_version)}"
  text="${text//\{\{PHP\}\}/${PROJECT_PHP:-$(config_get DEFAULT_PHP)}}"
  text="${text//\{\{DATABASE\}\}/${PROJECT_DATABASE:-none}}"
  text="${text//\{\{DOCROOT\}\}/$PROJECT_DOCROOT}"
  text="${text//\{\{URL\}\}/$(site_url "$PROJECT_NAME")}"
  text="${text//\{\{TEST_URL\}\}/https://$(test_host "$PROJECT_NAME")}"
  printf '%s\n' "$text"
}

agent_write() {
  local file
  file="$(agent_skill_file)"
  if [[ -f "$file" ]] && ! grep -q "$AGENT_MARKER" "$file"; then
    warn "já existe $AGENT_SKILL_DIR/SKILL.md que não foi gerado pelo dev — mantido"
    return 0
  fi
  mkdir -p "$(dirname "$file")"
  agent_render > "$file"
  ok "skill  $AGENT_SKILL_DIR/SKILL.md"
}

# ----------------------------------------------------------- bloco no CLAUDE.md
# Com um método spec-driven, o CLAUDE.md do projeto ganha um bloco marcado que
# manda o Claude Code carregar a skill do dev antes de cada fase. O resto do
# arquivo é do usuário e nunca é alterado.
agent_claude_file() { printf '%s\n' "$PROJECT_DIR/CLAUDE.md"; }

agent_claude_block() {
  local method="$1"
  printf '%s\n' "$AGENT_CLAUDE_BEGIN"
  printf '## Feature workflow\n\n'
  printf 'Specify and build features with the %s skill (`%s`). Load the `dev` skill once per session, before the first phase: it stays in context and says how to run, test and inspect this project, which gate to run and which sub-agent and model to use in each phase. Sub-agents load it themselves.\n' \
    "$(agent_tool_title "$method")" "$(agent_skill_name "$method")"
  printf '%s\n' "$AGENT_CLAUDE_END"
}

agent_claude_installed() { grep -qxF "$AGENT_CLAUDE_BEGIN" "$(agent_claude_file)" 2>/dev/null; }

# Tira o bloco do dev. As linhas em branco que o precedem e as do fim do
# arquivo saem junto; se não sobrar nada, o arquivo é apagado.
agent_claude_strip() {
  local file tmp
  file="$(agent_claude_file)"
  [[ -f "$file" ]] || return 0
  tmp="$(mktemp)"
  awk -v begin="$AGENT_CLAUDE_BEGIN" -v end="$AGENT_CLAUDE_END" '
    skip { if ($0 == end) skip = 0; next }
    $0 == begin { skip = 1; blanks = ""; next }
    /^[[:space:]]*$/ { blanks = blanks $0 "\n"; next }
    { printf "%s", blanks; blanks = ""; print }
  ' "$file" > "$tmp"
  cat "$tmp" > "$file"
  rm -f "$tmp"
  grep -q '[^[:space:]]' "$file" || rm -f "$file"
}

# Grava ou troca o bloco do método; sem método, tira o bloco.
agent_claude_sync() {
  local method file existed=0 tmp
  file="$(agent_claude_file)"
  if ! method="$(agent_method)"; then
    if agent_claude_installed; then
      agent_claude_strip
      ok "CLAUDE.md  bloco do dev removido (nenhum método instalado)"
    fi
    return 0
  fi
  if [[ -f "$file" ]]; then
    existed=1
    agent_claude_installed && existed=2
  fi
  tmp="$(mktemp)"
  agent_claude_block "$method" > "$tmp"
  if (( existed == 2 )); then
    # Troca no lugar, para o bloco não mudar de posição no arquivo.
    local out
    out="$(mktemp)"
    awk -v begin="$AGENT_CLAUDE_BEGIN" -v end="$AGENT_CLAUDE_END" -v block="$tmp" '
      skip { if ($0 == end) skip = 0; next }
      $0 == begin { while ((getline line < block) > 0) print line; close(block); skip = 1; next }
      { print }
    ' "$file" > "$out"
    cat "$out" > "$file"
    rm -f "$out"
  elif (( existed == 1 )); then
    { printf '\n'; cat "$tmp"; } >> "$file"
  else
    cat "$tmp" > "$file"
  fi
  rm -f "$tmp"
  ok "CLAUDE.md  bloco do $(agent_tool_title "$method")"
}

# ----------------------------------------------------------------- comandos
agent_add() {
  require_project
  local tool method="" all=0 want=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --playwright|--context7|--impeccable)
        want+=("${1#--}") ;;
      --github|--figma|--penpot)
        die "o dev não configura mais o ${1#--}: issues e pull requests ficam com o gh ($(agent_usage))" ;;
      --tlc)
        [[ -z "$method" || "$method" == tlc ]] || die "escolha um método só"
        method=tlc ;;
      --all)
        all=1 ;;
      *)
        die "opção desconhecida: $1 ($(agent_usage))" ;;
    esac
    shift
  done
  if (( all )); then
    want+=("${AGENT_TOOLS[@]}")
    [[ -n "$method" ]] || method=tlc
  fi
  if [[ -n "$method" ]]; then
    local other
    other="$(agent_method || true)"
    [[ -z "$other" || "$other" == "$method" ]] \
      || die "o projeto já usa o método $(agent_tool_title "$other"); tire-o antes de instalar outro"
  fi

  if (( ${#want[@]} > 0 )) || [[ -n "$method" ]]; then
    step "FERRAMENTAS DO CLAUDE CODE"
    for tool in "${AGENT_TOOLS[@]}"; do
      [[ " ${want[*]} " == *" $tool "* ]] || continue
      case "$tool" in
        playwright)
          install_browser
          browser_install_deps || true
          install_playwright_mcp || die "a instalação do Playwright MCP falhou"
          agent_mcp_write playwright ;;
        context7)
          ensure_context7
          agent_mcp_write context7 ;;
        impeccable)
          agent_install_skill impeccable ;;
      esac
    done
    [[ -n "$method" ]] && agent_install_skill "$method"
  fi

  step "SKILL DO DEV PARA O CLAUDE CODE"
  agent_retire
  agent_write
  agent_agents_sync
  agent_settings_sync
  agent_claude_sync
  agent_gitignore
  agent_pending
  blank
  hint "a skill descreve este projeto ($PROJECT_NAME); regenere após mudar o dev.conf, atualizar a aplicação ou instalar ferramentas: $DEV agent update"
  hint "faça commit do .mcp.json, do .claude/ e do CLAUDE.md: quem clonar prepara a máquina com $DEV agent update"
  blank
}

# Passos que dependem do usuário, para cada ferramenta presente no projeto.
agent_pending() {
  local opened=0

  if agent_tool_enabled context7 && [[ -z "$(key_value context7)" ]]; then
    (( opened++ )) || step "PARA TERMINAR A CONFIGURAÇÃO"
    info "Context7 (opcional): sem chave, a documentação vem com limites de uso menores"
    hint "crie uma chave em $CONTEXT7_KEYS_URL e grave com: $DEV agent key context7"
  fi
  if agent_tool_enabled impeccable && [[ ! -f "$PROJECT_DIR/PRODUCT.md" ]]; then
    (( opened++ )) || step "PARA TERMINAR A CONFIGURAÇÃO"
    info "impeccable: na primeira tela, o Claude Code roda /impeccable init e pergunta sobre o produto"
    hint "para adiantar, rode /impeccable init no Claude Code (gera o PRODUCT.md)"
  fi
  if agent_tool_enabled playwright; then
    (( opened++ )) || step "PARA TERMINAR A CONFIGURAÇÃO"
    ok "Playwright: pronto; o navegador só alcança $(site_url "$PROJECT_NAME"), https://$(test_host "$PROJECT_NAME") e o Mailpit"
  fi
  return 0
}

# ------------------------------------------------- esta máquina e o projeto
# O .mcp.json vem do git, mas cada servidor do dev precisa de um programa
# nesta máquina. Num clone, o dev agent update os instala.

AGENT_MACHINE_TOOLS=(playwright context7)

agent_machine_ready() {
  case "$1" in
    playwright) browser_installed && playwright_mcp_installed ;;
    context7)   context7_mcp_installed ;;
    *)          return 0 ;;
  esac
}

# As ferramentas do projeto que esta máquina ainda não tem.
agent_machine_missing() {
  local tool
  for tool in "${AGENT_MACHINE_TOOLS[@]}"; do
    agent_tool_enabled "$tool" && ! agent_machine_ready "$tool" && printf '%s\n' "$tool"
  done
  return 0
}

agent_machine_install() {
  local tool missing=()
  mapfile -t missing < <(agent_machine_missing)
  (( ${#missing[@]} > 0 )) || return 0
  step "FERRAMENTAS DO CLAUDE CODE NESTA MÁQUINA"
  for tool in "${missing[@]}"; do
    case "$tool" in
      playwright)
        install_browser
        browser_install_deps || true
        install_playwright_mcp || die "a instalação do Playwright MCP falhou" ;;
      context7)
        install_context7_mcp || die "a instalação do Context7 MCP falhou" ;;
    esac
  done
}

# Aviso do dev up: o projeto usa ferramentas que esta máquina não tem, ou
# ainda traz servidores que o dev não usa mais. Não instala nada: o Chrome é
# grande e pede sudo apt.
agent_machine_hint() {
  local tool missing=() titles="" retired
  for tool in impeccable "${AGENT_METHODS[@]}"; do
    agent_skill_outdated "$tool" || continue
    info "o $(agent_tool_title "$tool") do projeto está na versão $(agent_skill_version "$tool" || true); o dev fixa a $(agent_skill_pin "$tool")"
    hint "atualize com: $DEV agent update"
  done
  [[ -f "$(agent_mcp_json_file)" ]] || return 0
  mapfile -t missing < <(agent_machine_missing)
  retired="$(agent_mcp_retired list 2>/dev/null || true)"
  if [[ -n "$retired" ]]; then
    info "o .mcp.json ainda tem servidores que o dev não usa mais: ${retired//$'\n'/, }"
    hint "tire com: $DEV agent update"
  fi
  (( ${#missing[@]} > 0 )) || return 0
  for tool in "${missing[@]}"; do
    titles+="${titles:+, }$(agent_tool_title "$tool")"
  done
  info "o Claude Code deste projeto usa $titles, que esta máquina ainda não tem pronto"
  hint "prepare com: $DEV agent update"
}

# ------------------------------------------------------------- .gitignore
# Os arquivos do Claude Code que são do time vão para o git; os pessoais ficam
# fora, como o Claude Code espera: as permissões aprovadas
# (.claude/settings.local.json) e as notas pessoais (CLAUDE.local.md). Do
# impeccable, o contexto do produto e do design (PRODUCT.md, DESIGN.md,
# .impeccable/) é do time; a configuração local e o cache do hook, não. As
# pastas de trabalho dele (questions/, mocks/, review/...) se ignoram sozinhas.

AGENT_GIT_SHARED=(.mcp.json .claude/ CLAUDE.md .specs/ PRODUCT.md DESIGN.md .impeccable/)
AGENT_GIT_PERSONAL=(.claude/settings.local.json CLAUDE.local.md
  .impeccable/config.local.json .impeccable/hook.cache.json)
# O binário do impeccable (23 MB, um por sistema): o lançador da skill o baixa
# na primeira execução e confere contra o engine-checksums.txt versionado.
AGENT_GIT_MACHINE=(.claude/skills/impeccable/scripts/bin/)

agent_git_repo() { git -C "$PROJECT_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; }

# Se o .gitignore deixa o caminho de fora. Num diretório, vale o que há dentro.
agent_git_ignored() {
  local path="$1" probe="$1"
  [[ "$path" == */ ]] && probe="${path}SKILL.md"
  if agent_git_repo; then
    # Só o .gitignore do projeto conta: as regras globais desta máquina
    # (~/.config/git/ignore) não vão junto para quem clonar.
    git -C "$PROJECT_DIR" -c core.excludesFile=/dev/null check-ignore -q --no-index -- "$probe"
  else
    # Sem git, o dev entende o próprio .gitignore: /* ignora a raiz inteira e
    # cada !/<nome> libera um item dela.
    local file="$PROJECT_DIR/.gitignore" top="${path%%/*}"
    grep -qxF "/$path" "$file" && return 0
    grep -qx '/\*' "$file" || return 1
    ! grep -qxF "!/$top/" "$file" && ! grep -qxF "!/$top" "$file"
  fi
}

agent_gitignore() {
  local file="$PROJECT_DIR/.gitignore" path header=0 shared=() personal=() machine=()
  [[ -f "$file" ]] || return 0
  agent_gitignore_line() {
    (( header++ )) || printf '\n# Claude Code — acrescentado pelo dev agent\n' >> "$file"
    printf '%s\n' "$1" >> "$file"
  }
  [[ -z "$(tail -c1 "$file")" ]] || printf '\n' >> "$file"
  for path in "${AGENT_GIT_SHARED[@]}"; do
    agent_git_ignored "$path" || continue
    agent_gitignore_line "!/$path"
    shared+=("$path")
  done
  # Os pessoais depois: liberar .claude/ acima pode tê-los liberado também.
  for path in "${AGENT_GIT_PERSONAL[@]}"; do
    agent_git_ignored "$path" && continue
    agent_gitignore_line "/$path"
    personal+=("$path")
  done
  for path in "${AGENT_GIT_MACHINE[@]}"; do
    agent_git_ignored "$path" && continue
    agent_gitignore_line "/$path"
    machine+=("$path")
  done
  unset -f agent_gitignore_line
  (( ${#shared[@]} == 0 )) || ok ".gitignore  passa a versionar ${shared[*]}"
  (( ${#personal[@]} == 0 )) || ok ".gitignore  deixa de fora o que é pessoal: ${personal[*]}"
  (( ${#machine[@]} == 0 )) || ok ".gitignore  deixa de fora o que cada máquina baixa: ${machine[*]}"

  if agent_git_repo; then
    for path in "${AGENT_GIT_PERSONAL[@]}" "${AGENT_GIT_MACHINE[@]}"; do
      git -C "$PROJECT_DIR" ls-files --error-unmatch -- "$path" >/dev/null 2>&1 || continue
      warn "$path não é do time, mas já está no git"
      hint "tire do git sem apagar do disco: git rm -r --cached $path"
    done
  fi
  return 0
}

agent_remove() {
  require_project
  [[ $# -eq 0 ]] || die "uso: ${DEV_COMMAND:-$DEV agent} remove"
  if ! agent_installed; then
    info "nenhuma skill do dev instalada neste projeto"
    return 0
  fi

  step "REMOVENDO SKILL DO DEV"
  local kind dir
  for kind in "${AGENT_MCP_KINDS[@]}"; do
    agent_mcp_remove "$kind"
  done
  agent_claude_strip
  agent_agents_strip
  agent_settings_json remove 0 >/dev/null 2>&1 || true
  dir="$PROJECT_DIR/$AGENT_SKILL_DIR"
  rm -f "$dir/SKILL.md"
  rmdir "$dir" 2>/dev/null || true
  rmdir "$(dirname "$dir")" 2>/dev/null || true
  rmdir "$(dirname "$(dirname "$dir")")" 2>/dev/null || true
  ok "skill, subagentes, permissões, servidores MCP e bloco do CLAUDE.md gerados pelo dev removidos"
  local tool name
  for tool in impeccable "${AGENT_METHODS[@]}"; do
    name="$(agent_skill_name "$tool")"
    [[ -d "$PROJECT_DIR/.claude/skills/$name" ]] || continue
    if compgen -G "$PROJECT_DIR/.claude/agents/$name-*.md" >/dev/null; then
      hint "o $(agent_tool_title "$tool") veio do instalador oficial e continua em .claude/skills/$name e .claude/agents/$name-*.md; apague-os se não o quiser mais"
    else
      hint "o $(agent_tool_title "$tool") veio do instalador oficial e continua em .claude/skills/$name; apague a pasta se não o quiser mais"
    fi
  done
  blank
}

agent_update() {
  require_project
  step "ATUALIZANDO SKILL DO DEV"
  if ! agent_installed; then
    info "nenhuma skill do dev instalada — use: $DEV agent add"
    blank
    return 0
  fi
  # Servidores gravados no formato antigo (dev-browser, dev-docs, "dev docs
  # mcp") passam para o atual.
  local kind
  for kind in "${AGENT_MCP_KINDS[@]}"; do
    agent_mcp_legacy "$kind" && agent_mcp_write "$kind"
  done
  agent_retire
  local tool
  for tool in impeccable "${AGENT_METHODS[@]}"; do
    if agent_skill_outdated "$tool"; then
      agent_install_skill "$tool"
    fi
  done
  agent_write
  agent_agents_sync
  agent_settings_sync
  agent_claude_sync
  agent_gitignore
  agent_machine_install
  agent_pending
  blank
}

agent_list() {
  require_project
  step "CLAUDE CODE NESTE PROJETO"
  local tool
  agent_list_row "skill dev" "$AGENT_SKILL_DIR/SKILL.md" "$(agent_installed && echo 1)"
  for tool in "${AGENT_METHODS[@]}" "${AGENT_TOOLS[@]}"; do
    agent_list_row "$(agent_tool_title "$tool")" "$(agent_tool_where "$tool")" "$(agent_tool_enabled "$tool" && echo 1)"
  done
  blank
  hint "$(agent_usage)"
  blank
}

agent_list_row() {
  local label="$1" where="$2" on="$3" mark status_label
  if [[ -n "$on" ]]; then
    mark="${C_GREEN}✔${C_RESET}"; status_label="${C_GREEN}instalado${C_RESET}"
  else
    mark="${C_DIM}○${C_RESET}"; status_label="${C_DIM}disponível${C_RESET}"
  fi
  printf '  %b  %-16s %-34s %b\n' "$mark" "$label" "$where" "$status_label"
}

agent_tool_where() {
  case "$1" in
    playwright|context7) printf '.mcp.json  %s\n' "$(agent_mcp_name "$1")" ;;
    *)                   printf '.claude/skills/%s\n' "$(agent_skill_name "$1")" ;;
  esac
}

# ------------------------------------------------- servidores MCP do Claude
# Playwright e Context7 são iniciados pelo próprio comando dev. Nenhum leva
# caminho da máquina nem segredo, então o .mcp.json pode ir para o git.

AGENT_MCP_KINDS=(playwright context7)

agent_mcp_name() {
  case "$1" in
    playwright) printf 'dev-playwright\n' ;;
    context7)   printf 'dev-context7\n' ;;
    *)          return 1 ;;
  esac
}

# Nomes usados antes de as flags seguirem o nome das ferramentas.
agent_mcp_legacy_name() {
  case "$1" in
    playwright) printf 'dev-browser\n' ;;
    context7)   printf 'dev-docs\n' ;;
    *)          printf '\n' ;;
  esac
}

# Formatos antigos de uma entrada do dev, um por linha: "args <a> <b>" para
# os primeiros argumentos de um servidor stdio, "url <url>" para um remoto.
agent_mcp_legacy_forms() {
  case "$1" in
    context7) printf 'args docs mcp\n' ;;
  esac
  return 0
}

# Configuração do servidor, um campo por linha: "stdio", o comando e os
# argumentos; ou "http", a URL e, se houver, o cabeçalho Authorization.
agent_mcp_spec() {
  case "$1" in
    playwright) printf '%s\n' stdio "$(agent_dev_command)" browser mcp "$PROJECT_NAME" ;;
    context7)   printf '%s\n' stdio "$(agent_dev_command)" context7 mcp ;;
    *)          return 1 ;;
  esac
}

# O comando dev como o Claude Code o encontra: pelo nome, se estiver no PATH.
agent_dev_command() {
  if [[ "$(readlink -f "$(command -v dev 2>/dev/null)" 2>/dev/null || true)" == "$DEV_ROOT/dev" ]]; then
    printf 'dev\n'
  else
    printf '%s\n' "$DEV_ROOT/dev"
  fi
}

agent_node() {
  node_bin 2>/dev/null || command -v node 2>/dev/null || return 1
}

agent_mcp_json_file() { printf '%s\n' "$PROJECT_DIR/.mcp.json"; }

# Trecho para acrescentar à mão quando o dev não consegue editar o arquivo.
agent_mcp_snippet() {
  local spec=() name entry list="" arg
  mapfile -t spec < <(agent_mcp_spec "$1")
  name="$(agent_mcp_name "$1")"
  if [[ "${spec[0]}" == stdio ]]; then
    for arg in "${spec[@]:2}"; do list+="${list:+, }\"$arg\""; done
    entry="{ \"command\": \"${spec[1]}\", \"args\": [$list] }"
  elif [[ -n "${spec[2]:-}" ]]; then
    entry="{ \"type\": \"http\", \"url\": \"${spec[1]}\", \"headers\": { \"Authorization\": \"${spec[2]}\" } }"
  else
    entry="{ \"type\": \"http\", \"url\": \"${spec[1]}\" }"
  fi
  printf '{ "mcpServers": { "%s": %s } }\n' "$name" "$entry"
}

# Acrescenta, troca, confere ou tira a entrada do dev no .mcp.json,
# preservando as outras. JSON inválido não é tocado. A entrada é do dev quando
# os argumentos começam por "<comando do dev> mcp" (stdio) ou quando a URL é a
# do servidor (http). A entrada com o nome antigo sai quando a nova entra.
#   saída: 0 ok · 1 ausente (has) · 2 sem Node · 3 JSON inválido · 4 servidor alheio
agent_mcp_json() {
  local action="$1" kind="$2" file node spec=()
  file="$(agent_mcp_json_file)"
  node="$(agent_node)" || return 2
  mapfile -t spec < <(agent_mcp_spec "$kind")
  AGENT_MCP_LEGACY="$(agent_mcp_legacy_forms "$kind")" "$node" -e '
    const fs = require("fs");
    const [action, file, name, legacy, mode, ...rest] = process.argv.slice(1);
    let expected;
    if (mode === "stdio") {
      const [command, ...args] = rest;
      expected = { command, args };
    } else {
      const [url, auth] = rest;
      expected = { type: "http", url };
      if (auth) expected.headers = { Authorization: auth };
    }
    const current = (e) => !!e && (mode === "stdio"
      ? Array.isArray(e.args) && expected.args.slice(0, 2).every((a, i) => e.args[i] === a)
      : e.url === expected.url);
    const forms = (process.env.AGENT_MCP_LEGACY || "").split("\n").filter(Boolean).map((l) => l.split(" "));
    const old = (e) => !!e && !current(e) && forms.some(([kind, ...v]) => kind === "url"
      ? e.url === v[0]
      : Array.isArray(e.args) && v.every((a, i) => e.args[i] === a));
    const ours = (e) => current(e) || old(e);
    let data = {};
    if (fs.existsSync(file)) {
      try { data = JSON.parse(fs.readFileSync(file, "utf8")); } catch (e) { process.exit(3); }
    }
    const servers = data.mcpServers || {};
    if (action === "has") process.exit(ours(servers[name]) || (legacy && ours(servers[legacy])) ? 0 : 1);
    if (action === "legacy") process.exit(old(servers[name]) || (legacy && ours(servers[legacy])) ? 0 : 1);
    let changed = false;
    if (legacy && ours(servers[legacy])) { delete servers[legacy]; changed = true; }
    if (action === "add") {
      if (servers[name] && !ours(servers[name])) process.exit(4);
      servers[name] = expected;
      changed = true;
    } else if (ours(servers[name])) {
      delete servers[name];
      changed = true;
    }
    if (!changed) process.exit(0);
    if (Object.keys(servers).length === 0) delete data.mcpServers; else data.mcpServers = servers;
    if (Object.keys(data).length === 0) { fs.unlinkSync(file); process.exit(0); }
    fs.writeFileSync(file, JSON.stringify(data, null, 2) + "\n");
  ' "$action" "$file" "$(agent_mcp_name "$kind")" "$(agent_mcp_legacy_name "$kind")" "${spec[@]}"
}

agent_mcp_installed() {
  [[ -f "$(agent_mcp_json_file)" ]] && agent_mcp_json has "$1" >/dev/null 2>&1
}

agent_mcp_legacy() {
  [[ -f "$(agent_mcp_json_file)" ]] && agent_mcp_json legacy "$1" >/dev/null 2>&1
}

agent_mcp_write() {
  local kind="$1" name rc=0
  name="$(agent_mcp_name "$kind")"
  agent_mcp_json add "$kind" || rc=$?
  case "$rc" in
    0) ok "$(agent_tool_title "$kind")  .mcp.json  servidor $name" ;;
    2) warn "sem Node para editar o .mcp.json — acrescente à mão:"
       agent_mcp_snippet "$kind" | sed 's/^/     /' ;;
    3) warn "o .mcp.json não é JSON válido — mantido; acrescente à mão:"
       agent_mcp_snippet "$kind" | sed 's/^/     /' ;;
    4) warn "o .mcp.json já tem um servidor $name que não é do dev — mantido" ;;
    *) warn "não consegui editar o .mcp.json" ;;
  esac
}

agent_mcp_remove() {
  [[ -f "$(agent_mcp_json_file)" ]] || return 0
  agent_mcp_json remove "$1" >/dev/null 2>&1 || true
}

# ------------------------------------------------ servidores que saíram do dev
# O dev já gravou servidores do GitHub (pelo mcp-remote ou remoto, com o token
# do dev), do Figma e do Penpot. Só sai a entrada no formato que o dev
# escreveu; um servidor com o mesmo nome configurado à mão fica.
#   agent_mcp_retired list    nomes das entradas a tirar, um por linha
#   agent_mcp_retired remove  tira as entradas e lista o que saiu
agent_mcp_retired() {
  local action="$1" file node
  file="$(agent_mcp_json_file)"
  [[ -f "$file" ]] || return 0
  node="$(agent_node)" || return 2
  "$node" -e '
    const fs = require("fs");
    const [action, file] = process.argv.slice(1);
    let data;
    try { data = JSON.parse(fs.readFileSync(file, "utf8")); } catch (e) { process.exit(3); }
    const servers = data.mcpServers || {};
    const args = (e, ...want) => Array.isArray(e.args) && want.every((a, i) => e.args[i] === a);
    const retired = {
      github: (e) => args(e, "agent", "mcp", "github") || e.url === "https://api.githubcopilot.com/mcp/",
      figma:  (e) => e.url === "https://mcp.figma.com/mcp",
      penpot: (e) => typeof e.url === "string" && e.url.includes("/mcp/stream?userToken=${PENPOT_MCP_KEY"),
    };
    const gone = Object.keys(retired).filter((name) => servers[name] && retired[name](servers[name]));
    gone.forEach((name) => console.log(name));
    if (action !== "remove" || gone.length === 0) process.exit(0);
    gone.forEach((name) => delete servers[name]);
    if (Object.keys(servers).length === 0) delete data.mcpServers; else data.mcpServers = servers;
    if (Object.keys(data).length === 0) fs.unlinkSync(file);
    else fs.writeFileSync(file, JSON.stringify(data, null, 2) + "\n");
  ' "$action" "$file"
}

# Tira do projeto o que saiu do dev e, desta máquina, o que só servia a isso:
# o mcp-remote, o bloco do ~/.bashrc e as chaves do GitHub e do Penpot.
agent_retire() {
  local gone=()
  mapfile -t gone < <(agent_mcp_retired remove 2>/dev/null || true)
  if (( ${#gone[@]} > 0 )); then
    ok ".mcp.json  servidores que o dev não usa mais removidos: ${gone[*]}"
    [[ " ${gone[*]} " == *" github "* ]] \
      && hint "issues e pull requests ficam com o gh: gh auth login, se esta máquina ainda não entrou"
  fi
  if [[ -d "$DEV_RUNTIME/mcp-remote" || -d "$DEV_HOME/mcp-remote" ]]; then
    rm -rf "$DEV_RUNTIME/mcp-remote" "$DEV_HOME/mcp-remote"
    ok "mcp-remote removido desta máquina"
  fi
  key_retire
}

# Um .mcp.json antigo ainda chama "dev agent mcp github". A saída padrão é do
# protocolo MCP: o aviso vai para a saída de erro.
agent_mcp_retired_serve() {
  die "o servidor do GitHub saiu do dev; tire-o do projeto com: $DEV agent update"
}

# ---------------------------------------------------------- subagentes do TLC
# Com o TLC, cada fase tem um subagente em .claude/agents com o modelo e o
# esforço dela (lib/agent/agents). Sem método, os gerados pelo dev saem; um
# arquivo com o mesmo nome que o dev não gerou fica como está.
agent_agents_templates() {
  local file
  for file in "$DEV_ROOT"/lib/agent/agents/*.md; do
    [[ -f "$file" ]] && printf '%s\n' "$file"
  done
  return 0
}

agent_agents_sync() {
  local template target dir="$PROJECT_DIR/$AGENT_AGENTS_DIR" written=() kept=()
  if ! agent_method >/dev/null; then
    agent_agents_strip
    return 0
  fi
  while IFS= read -r template; do
    target="$dir/$(basename "$template")"
    if [[ -f "$target" ]] && ! grep -q "$AGENT_MARKER" "$target"; then
      kept+=("$(basename "$template" .md)")
      continue
    fi
    mkdir -p "$dir"
    if ! cmp -s "$template" "$target"; then
      cp "$template" "$target"
    fi
    written+=("$(basename "$template" .md)")
  done < <(agent_agents_templates)
  (( ${#written[@]} == 0 )) || ok "subagentes  $AGENT_AGENTS_DIR/  ${written[*]}"
  (( ${#kept[@]} == 0 )) || warn "já existem subagentes que o dev não gerou, mantidos: ${kept[*]}"
  return 0
}

# Tira os subagentes gerados pelo dev, inclusive os de uma versão anterior
# que não estão mais em lib/agent/agents.
agent_agents_strip() {
  local file dir="$PROJECT_DIR/$AGENT_AGENTS_DIR" removed=0
  for file in "$dir"/dev-*.md; do
    [[ -f "$file" ]] && grep -q "$AGENT_MARKER" "$file" || continue
    rm -f "$file"
    removed=1
  done
  (( removed )) && rmdir "$dir" 2>/dev/null || true
  return 0
}

# ---------------------------------------------------------- .claude/settings.json
# Permissões dos comandos do dev, com o comando como o Claude Code o chama.
# Liberados: os que só leem, testam ou guardam um ponto de volta. Negados: os
# destrutivos e as chamadas diretas às ferramentas que só existem pelo dev.
# "dev exec" e "dev db query" continuam pedindo aprovação: liberá-los liberaria
# qualquer comando ou SQL.
agent_settings_rules() {
  local kind="$1" dev sub
  dev="$(agent_dev_command)"
  case "$kind" in
    allow)
      for sub in gate lint test logs status snapshot snapshots schedule worker "agent list"; do
        printf 'Bash(%s %s *)\n' "$dev" "$sub"
      done ;;
    deny)
      for sub in destroy "db import" passwd uninstall; do
        printf 'Bash(%s %s *)\n' "$dev" "$sub"
      done
      printf 'Bash(%s *)\n' php composer mysql wp ;;
  esac
}

agent_settings_file() { printf '%s\n' "$PROJECT_DIR/.claude/settings.json"; }

# Acrescenta ou tira as regras do dev, preservando as outras. O modelo e o
# esforço só entram quando faltam, e só saem quando ainda são os do dev.
#   agent_settings_json <add|remove> <método 0|1>
#   saída: 0 ok · 2 sem Node · 3 JSON inválido
agent_settings_json() {
  local action="$1" method="$2" file node
  file="$(agent_settings_file)"
  [[ "$action" == add || -f "$file" ]] || return 0
  node="$(agent_node)" || return 2
  AGENT_ALLOW="$(agent_settings_rules allow)" AGENT_DENY="$(agent_settings_rules deny)" "$node" -e '
    const fs = require("fs");
    const [action, file, method, model, effort] = process.argv.slice(1);
    const lines = (v) => (process.env[v] || "").split("\n").filter(Boolean);
    const rules = { allow: lines("AGENT_ALLOW"), deny: lines("AGENT_DENY") };
    let data = {};
    if (fs.existsSync(file)) {
      try { data = JSON.parse(fs.readFileSync(file, "utf8")); } catch (e) { process.exit(3); }
    }
    const before = JSON.stringify(data);
    const perms = data.permissions || {};
    for (const kind of ["allow", "deny"]) {
      let list = Array.isArray(perms[kind]) ? perms[kind] : [];
      if (action === "add") {
        for (const rule of rules[kind]) if (!list.includes(rule)) list.push(rule);
      } else {
        list = list.filter((rule) => !rules[kind].includes(rule));
      }
      if (list.length) perms[kind] = list; else delete perms[kind];
    }
    if (Object.keys(perms).length) data.permissions = perms; else delete data.permissions;
    const wanted = action === "add" && method === "1";
    for (const [key, value] of [["model", model], ["effortLevel", effort]]) {
      if (wanted && data[key] === undefined) data[key] = value;
      if (!wanted && data[key] === value) delete data[key];
    }
    if (JSON.stringify(data) === before) process.exit(0);
    if (Object.keys(data).length === 0) { if (fs.existsSync(file)) fs.unlinkSync(file); process.exit(0); }
    fs.mkdirSync(require("path").dirname(file), { recursive: true });
    fs.writeFileSync(file, JSON.stringify(data, null, 2) + "\n");
    console.log("changed");
  ' "$action" "$file" "$method" "$AGENT_SETTINGS_MODEL" "$AGENT_SETTINGS_EFFORT"
}

agent_settings_sync() {
  local method=0 rc=0 out
  agent_method >/dev/null && method=1
  out="$(agent_settings_json add "$method")" || rc=$?
  case "$rc" in
    0) if [[ -n "$out" ]]; then
         if (( method )); then
           ok ".claude/settings.json  permissões dos comandos do dev e sessão principal no Opus, esforço alto"
         else
           ok ".claude/settings.json  permissões dos comandos do dev"
         fi
       fi ;;
    2) warn "sem Node para editar o .claude/settings.json — as permissões do dev ficaram de fora" ;;
    3) warn "o .claude/settings.json não é JSON válido — mantido, sem as permissões do dev" ;;
  esac
  return 0
}
