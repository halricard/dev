#!/usr/bin/env bash
# GitHub CLI. O dev o instala, quando falta, pelo repositório apt oficial
# (cli.github.com), o que pede sudo. O login é sempre manual (gh auth login):
# o dev só diz se falta. Um gh que já existia nunca é removido.

CLAUDE_GH_KEYRING="/etc/apt/keyrings/githubcli-archive-keyring.gpg"
CLAUDE_GH_LIST="/etc/apt/sources.list.d/github-cli.list"

claude_gh_title() { printf 'GITHUB CLI\n'; }

claude_gh_check() {
  if ! has gh; then
    CHECK_STATE="missing"
    return 0
  fi
  local version
  version="$(gh --version 2>/dev/null | awk 'NR==1 {print $3}' || true)"
  if gh auth status </dev/null >/dev/null 2>&1; then
    CHECK_STATE="ok"
    CHECK_DETAIL="gh $version, autenticado"
  else
    CHECK_STATE="action"
    CHECK_DETAIL="gh $version, sem login"
    CHECK_HINT="faça o login no terminal: gh auth login"
  fi
}

claude_gh_plan() {
  info "gh: repositório apt oficial cli.github.com e pacote gh (pede sudo)"
}

claude_gh_install() {
  if has gh; then
    claude_state_record gh existing
    claude_state_set gh preexisting 1
    return 0
  fi
  has apt-get || { bad "sem apt: instale o gh pelo método da sua distribuição — https://cli.github.com"; return 1; }
  info "o gh vem do repositório apt oficial do GitHub CLI; o apt pede sudo"
  claude_confirm "adicionar o repositório e instalar o gh?" || { bad "gh não instalado"; return 1; }
  local keyring
  keyring="$(scratch)/githubcli-archive-keyring.gpg"
  curl -fsSL -o "$keyring" https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    || { bad "não consegui baixar a chave do repositório do gh"; return 1; }
  sudo mkdir -p -m 755 /etc/apt/keyrings || return 1
  sudo install -m 0644 "$keyring" "$CLAUDE_GH_KEYRING" || return 1
  printf 'deb [arch=%s signed-by=%s] https://cli.github.com/packages stable main\n' \
    "$(dpkg --print-architecture)" "$CLAUDE_GH_KEYRING" \
    | sudo tee "$CLAUDE_GH_LIST" >/dev/null || return 1
  sudo apt-get update && sudo apt-get install -y gh || return 1
  claude_state_record gh apt
  ok "gh $(gh --version 2>/dev/null | awk 'NR==1 {print $3}' || true)"
}

claude_gh_update() {
  info "o gh se atualiza pelo apt (sudo apt upgrade gh)"
}

claude_gh_remove() {
  if [[ "$(claude_state_get gh preexisting)" == 1 || "$(claude_state_get gh method)" != apt ]]; then
    info "o gh que já existia antes do dev fica"
    return 0
  fi
  claude_confirm "remover o pacote gh e o repositório apt dele?" || { info "gh mantido"; return 0; }
  sudo apt-get remove -y gh && sudo rm -f "$CLAUDE_GH_LIST" "$CLAUDE_GH_KEYRING"
}
