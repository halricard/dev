#!/usr/bin/env bash
# Plugin do próprio dev: /dev:status, /dev:doctor, /dev:help e a skill que
# ensina o Claude Code a usar os comandos do dev nos projetos. O marketplace é
# este repositório (.claude-plugin/marketplace.json), adicionado pelo caminho.
#
# Junto com o plugin, um bloco curto no CLAUDE.md global (~/.claude/CLAUDE.md),
# entre as marcas abaixo, diz quando usar o Context7, o Impeccable, o Playwright
# e o dev. O resto do arquivo não é tocado; sem o arquivo, o dev o cria. O
# CLAUDE.md de cada projeto (o do /init) é outro arquivo e fica com o projeto.

# Idioma das respostas: a chave "language" do settings.json, oficial do Claude
# Code. O dev só a grava quando falta; um idioma que o usuário escolheu fica.
CLAUDE_DEV_LANGUAGE="Brazilian Portuguese"

CLAUDE_DEV_MARKETPLACE="dev"
CLAUDE_DEV_PLUGIN="dev@dev"
CLAUDE_DEV_BLOCK_BEGIN="<!-- >>> dev claude -->"
CLAUDE_DEV_BLOCK_END="<!-- <<< dev claude -->"

# As linhas do Context7, do Impeccable e do Playwright só entram com o
# componente selecionado: a instrução não aponta para o que não está instalado.
claude_dev_block() {
  printf '%s\n' "$CLAUDE_DEV_BLOCK_BEGIN" '## Ferramentas de IA do dev'
  cat <<'MD'
- Fale com o usuário em português do Brasil: respostas, perguntas, opções de menu e resumos, mesmo quando a skill estiver em inglês.
- Feature nova ou mudança com várias partes: use a skill `spec` do dev (`/dev:spec`).
MD
  if claude_block_selected context7; then
    printf '%s\n' '- Documentação de biblioteca ou framework: consulte o Context7 antes de escrever código que dependa da API.'
  fi
  if claude_block_selected impeccable; then
    printf '%s\n' '- Tela, componente ou estilo: use a skill `impeccable`.'
  fi
  if claude_block_selected playwright; then
    printf '%s\n' '- Depois de mudar a interface, confira no navegador com o Playwright (projetos do dev: `https://<projeto>.localhost`).'
  fi
  printf '%s\n' '- Em projeto com `dev.conf`, rode PHP, Composer, Node, testes e lint pelo `dev` (skill `dev-environment`).' \
    "$CLAUDE_DEV_BLOCK_END"
}

# A seleção que o install vai gravar, quando há uma; senão, a gravada.
claude_block_selected() {
  if (( ${#CLAUDE_PENDING_SELECTION[@]} )); then
    line_in "$1" < <(printf '%s\n' "${CLAUDE_PENDING_SELECTION[@]}")
  else
    claude_selected "$1"
  fi
}

claude_dev_language() {
  [[ -f "$CLAUDE_SETTINGS" ]] || return 0
  jq -r '.language // ""' "$CLAUDE_SETTINGS" 2>/dev/null || true
}

claude_dev_language_write() {
  [[ -n "$(claude_dev_language)" ]] && return 0
  [[ -f "$CLAUDE_SETTINGS" ]] || { mkdir -p "$CLAUDE_HOME"; printf '{}\n' > "$CLAUDE_SETTINGS"; }
  json_edit "$CLAUDE_SETTINGS" '.language = $l' --arg l "$CLAUDE_DEV_LANGUAGE" || return 1
  claude_state_set dev language 1
  ok "respostas em português (language no settings.json)"
}

claude_dev_language_remove() {
  [[ "$(claude_state_get dev language)" == 1 && "$(claude_dev_language)" == "$CLAUDE_DEV_LANGUAGE" ]] || return 0
  json_edit "$CLAUDE_SETTINGS" 'del(.language)'
}

claude_dev_instructions() { printf '%s\n' "$CLAUDE_HOME/CLAUDE.md"; }

# O arquivo sem o bloco do dev.
claude_dev_without_block() {
  awk -v begin="$CLAUDE_DEV_BLOCK_BEGIN" -v end="$CLAUDE_DEV_BLOCK_END" '
    $0 == begin { skip = 1; next }
    $0 == end   { skip = 0; next }
    !skip' "$1"
}

claude_dev_block_current() {
  local file
  file="$(claude_dev_instructions)"
  [[ -f "$file" ]] || return 1
  [[ "$(awk -v begin="$CLAUDE_DEV_BLOCK_BEGIN" -v end="$CLAUDE_DEV_BLOCK_END" '
          $0 == begin { inside = 1 } inside { print } $0 == end { inside = 0 }' "$file")" == "$(claude_dev_block)" ]]
}

# Grava o bloco no fim do arquivo, trocando um anterior; o resto fica como estava.
claude_dev_block_write() {
  local file tmp rest
  file="$(claude_dev_instructions)"
  mkdir -p "$(dirname "$file")"
  tmp="$(mktemp -p "$DEV_TMP")"
  rest=""
  [[ -f "$file" ]] && rest="$(claude_dev_without_block "$file")"
  {
    if [[ -n "${rest//[[:space:]]/}" ]]; then
      printf '%s\n\n' "$rest"
    fi
    claude_dev_block
  } > "$tmp"
  if [[ -f "$file" ]]; then
    chmod --reference="$file" "$tmp" 2>/dev/null || true
  fi
  mv "$tmp" "$file" || return 1
  ok "instruções do dev no CLAUDE.md global"
}

# Depois de mudar a seleção: o bloco do dev instalado segue a seleção nova.
claude_dev_block_sync() {
  (( CLAUDE_PLAN )) && return 0
  claude_recorded dev || return 0
  claude_dev_block_current && return 0
  claude_dev_block_write
}

claude_dev_block_remove() {
  local file rest
  file="$(claude_dev_instructions)"
  [[ -f "$file" ]] || return 0
  grep -qxF "$CLAUDE_DEV_BLOCK_BEGIN" "$file" || return 0
  rest="$(claude_dev_without_block "$file")"
  if [[ -n "${rest//[[:space:]]/}" ]]; then
    printf '%s\n' "$rest" > "$file"
  else
    rm -f "$file"
  fi
  ok "instruções do dev tiradas do CLAUDE.md global"
}

claude_dev_title() { printf 'PLUGIN DO DEV\n'; }

claude_dev_plugin_version() {
  jq -r '.version // ""' "$DEV_ROOT/claude-plugin/.claude-plugin/plugin.json" 2>/dev/null || true
}

claude_dev_check() {
  local version wanted
  if ! claude_plugin_installed "$CLAUDE_DEV_PLUGIN"; then
    CHECK_STATE="missing"
    return 0
  fi
  version="$(claude_plugin_field "$CLAUDE_DEV_PLUGIN" version)"
  wanted="$(claude_dev_plugin_version)"
  CHECK_DETAIL="plugin $version  /dev:spec /dev:status /dev:doctor /dev:help"
  if [[ "$(claude_plugin_field "$CLAUDE_DEV_PLUGIN" enabled)" == false ]]; then
    CHECK_STATE="warn"
    CHECK_DETAIL="plugin $version desativado"
    CHECK_HINT="ative com: claude plugin enable $CLAUDE_DEV_PLUGIN"
  elif [[ -n "$wanted" && "$version" != "$wanted" ]]; then
    CHECK_STATE="outdated"
    CHECK_DETAIL="plugin $version (este repositório traz o $wanted)"
  else
    CHECK_STATE="ok"
  fi
  if [[ "$CHECK_STATE" == ok ]] && ! claude_dev_block_current; then
    CHECK_STATE="outdated"
    CHECK_DETAIL="plugin $version, sem as instruções atuais no CLAUDE.md global"
  elif [[ "$CHECK_STATE" == ok && -z "$(claude_dev_language)" ]]; then
    CHECK_STATE="outdated"
    CHECK_DETAIL="plugin $version, sem o idioma das respostas (language)"
  fi
  return 0
}

claude_dev_plan() {
  if [[ "$CHECK_STATE" == missing ]]; then
    info "dev: marketplace local ${DEV_ROOT/#$HOME/\~} e plugin $CLAUDE_DEV_PLUGIN"
  elif [[ "$(claude_plugin_field "$CLAUDE_DEV_PLUGIN" version)" != "$(claude_dev_plugin_version)" ]]; then
    info "dev: atualiza o plugin do dev para o $(claude_dev_plugin_version)"
  fi
  claude_dev_block_current \
    || info "dev: bloco de instruções no CLAUDE.md global (~/.claude/CLAUDE.md), sem tocar no resto"
  [[ -n "$(claude_dev_language)" ]] \
    || info "dev: respostas em português (\"language\": \"$CLAUDE_DEV_LANGUAGE\" no settings.json)"
}

claude_dev_install() {
  if claude_plugin_installed "$CLAUDE_DEV_PLUGIN" \
     && [[ "$(claude_plugin_field "$CLAUDE_DEV_PLUGIN" version)" != "$(claude_dev_plugin_version)" ]]; then
    claude_dev_update
    return
  fi
  claude_marketplace_ensure "$CLAUDE_DEV_MARKETPLACE" "$DEV_ROOT" || return 1
  claude_plugin_install "$CLAUDE_DEV_PLUGIN" || return 1
  claude_dev_block_current || claude_dev_block_write || return 1
  local language_set
  language_set="$(claude_state_get dev language)"
  claude_state_record dev plugin "$(claude_dev_plugin_version)"
  [[ -n "$language_set" ]] && claude_state_set dev language "$language_set"
  claude_dev_language_write || return 1
  claude_state_set dev plugin "$CLAUDE_DEV_PLUGIN"
}

claude_dev_update() {
  claude_marketplace_ensure "$CLAUDE_DEV_MARKETPLACE" "$DEV_ROOT" || return 1
  claude_exec "marketplace $CLAUDE_DEV_MARKETPLACE" claude plugin marketplace update "$CLAUDE_DEV_MARKETPLACE" || return 1
  if claude_plugin_installed "$CLAUDE_DEV_PLUGIN"; then
    claude_exec "plugin $CLAUDE_DEV_PLUGIN" claude plugin update "$CLAUDE_DEV_PLUGIN" --scope user || return 1
  else
    claude_plugin_install "$CLAUDE_DEV_PLUGIN" || return 1
  fi
  claude_dev_block_current || claude_dev_block_write || return 1
  local language_set
  language_set="$(claude_state_get dev language)"
  claude_state_record dev plugin "$(claude_dev_plugin_version)"
  [[ -n "$language_set" ]] && claude_state_set dev language "$language_set"
  claude_dev_language_write || return 1
  claude_state_set dev plugin "$CLAUDE_DEV_PLUGIN"
}

claude_dev_remove() {
  claude_dev_language_remove || return 1
  claude_dev_block_remove
  claude_plugin_remove "$CLAUDE_DEV_PLUGIN" || return 1
  if line_in "$CLAUDE_DEV_MARKETPLACE" < <(claude_marketplace_names); then
    claude_exec "remover o marketplace $CLAUDE_DEV_MARKETPLACE" \
      claude plugin marketplace remove "$CLAUDE_DEV_MARKETPLACE" || return 1
  fi
}
