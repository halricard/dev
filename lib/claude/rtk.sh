#!/usr/bin/env bash
# RTK (Rust Token Killer): binário da release oficial, conferido pelo sha256 do
# checksums.txt, em ~/.dev/runtime/rtk/<versão> com um link no PATH, e a
# integração oficial com o Claude Code (rtk init -g): o hook "rtk hook claude"
# no settings.json, o RTK.md curto e a referência @RTK.md no CLAUDE.md global.
# O próprio RTK edita o settings.json, preservando os outros hooks; o dev não
# mexe na entrada dele.
#
# Existe outro "rtk" (Rust Type Kit); o certo responde ao "rtk gain". Um rtk que
# já estava na máquina é usado como está e nunca é apagado pelo dev.

RTK_HOOK_COMMAND="rtk hook claude"

claude_rtk_title() { printf 'RTK\n'; }

claude_rtk_prefix() { printf '%s\n' "$DEV_RUNTIME/rtk/$RTK_VERSION"; }

claude_rtk_target() {
  case "$(uname -m)" in
    x86_64)        printf 'x86_64\n' ;;
    aarch64|arm64) printf 'aarch64\n' ;;
    *)             return 1 ;;
  esac
}

claude_rtk_bin() { command -v rtk 2>/dev/null || true; }

# O rtk do PATH é o do dev quando aponta para ~/.dev/runtime/rtk.
claude_rtk_owned_binary() {
  local bin
  bin="$(claude_rtk_bin)"
  [[ -n "$bin" && "$(readlink -f "$bin")" == "$DEV_RUNTIME/rtk/"* ]]
}

claude_rtk_version() {
  local bin
  bin="$(claude_rtk_bin)"
  [[ -n "$bin" ]] || return 0
  "$bin" --version 2>/dev/null | awk '{print $2}' || true
}

claude_rtk_genuine() {
  local bin
  bin="$(claude_rtk_bin)"
  [[ -n "$bin" ]] && "$bin" gain </dev/null >/dev/null 2>&1
}

claude_rtk_check() {
  local bin version hooks
  bin="$(claude_rtk_bin)"
  hooks="$(claude_hook_count "$RTK_HOOK_COMMAND")"
  if [[ -z "$bin" ]]; then
    CHECK_STATE="missing"
    (( hooks > 0 )) && { CHECK_STATE="broken"; CHECK_DETAIL="hook registrado, mas o rtk não está no PATH"; }
    return 0
  fi
  version="$(claude_rtk_version)"
  if ! claude_rtk_genuine; then
    CHECK_STATE="warn"
    CHECK_DETAIL="$bin não responde ao rtk gain — não é o Rust Token Killer"
    CHECK_HINT="tire o outro rtk (cargo uninstall rtk) e rode: $DEV claude install --component rtk"
    return 0
  fi
  if (( hooks == 0 )); then
    CHECK_STATE="missing"
    CHECK_DETAIL="rtk $version presente, sem o hook do Claude Code"
    return 0
  fi
  CHECK_STATE="ok"
  CHECK_DETAIL="rtk $version, hook registrado"
  CHECK_HINT=""
  if (( hooks > 1 )); then
    CHECK_STATE="broken"
    CHECK_DETAIL="rtk $version, hook registrado $hooks vezes"
  elif ! claude_rtk_owned_binary; then
    CHECK_DETAIL="rtk $version (instalado fora do dev), hook registrado"
    [[ "$version" != "$RTK_VERSION" ]] && CHECK_HINT="o dev fixa o rtk $RTK_VERSION; o $bin que já existia fica como está"
  elif [[ "$version" != "$RTK_VERSION" ]]; then
    CHECK_STATE="outdated"
    CHECK_DETAIL="rtk $version (o dev fixa o $RTK_VERSION)"
  fi
  return 0
}

claude_rtk_plan() {
  local bin
  bin="$(claude_rtk_bin)"
  if [[ -z "$bin" ]] || { claude_rtk_owned_binary && [[ "$(claude_rtk_version)" != "$RTK_VERSION" ]]; }; then
    info "rtk: binário $RTK_VERSION da release oficial (sha256) em ~/.dev/runtime/rtk, link em $(claude_rtk_link_dir)"
  fi
  info "rtk: rtk init -g (hook no settings.json, RTK.md e @RTK.md no CLAUDE.md global)"
}

# Pasta do PATH onde o link do rtk entra, a mesma regra do comando dev.
claude_rtk_link_dir() {
  local dir
  for dir in "$HOME/.local/bin" "$HOME/bin"; do
    [[ ":$PATH:" == *":$dir:"* ]] && { printf '%s\n' "$dir"; return 0; }
  done
  printf '%s\n' "$HOME/.local/bin"
}

claude_rtk_install_binary() {
  local target sha tarball prefix dir
  target="$(claude_rtk_target)" || { bad "o RTK não publica binário para $(uname -m)"; return 1; }
  sha="RTK_SHA256_${target^^}"
  prefix="$(claude_rtk_prefix)"
  tarball="$( (download \
    "https://github.com/rtk-ai/rtk/releases/download/v$RTK_VERSION/rtk-$target-unknown-linux-musl.tar.gz" \
    "rtk-$RTK_VERSION-$target.tar.gz" "${!sha}") )" || return 1
  mkdir -p "$prefix"
  tar -xzf "$tarball" -C "$prefix" rtk || { rm -rf "$prefix"; bad "não consegui extrair o rtk"; return 1; }
  chmod +x "$prefix/rtk"
  dir="$(claude_rtk_link_dir)"
  mkdir -p "$dir"
  if [[ -e "$dir/rtk" && ! -L "$dir/rtk" ]]; then
    bad "já existe um $dir/rtk que não é do dev — o dev não o substitui"
    return 1
  fi
  ln -sfn "$prefix/rtk" "$dir/rtk"
  hash -r
  [[ ":$PATH:" == *":$dir:"* ]] || warn "$dir não está no PATH — o hook do Claude Code chama o rtk pelo nome"
  ok "rtk $RTK_VERSION  em $dir"
}

claude_rtk_install() {
  local bin preexisting=0
  bin="$(claude_rtk_bin)"
  if [[ -n "$bin" ]] && ! claude_rtk_owned_binary; then
    claude_rtk_genuine || { bad "o rtk em $bin não é o Rust Token Killer (falha no rtk gain)"; return 1; }
    preexisting=1
    info "usando o rtk $(claude_rtk_version) que já estava em $bin"
  elif [[ -z "$bin" ]] || [[ "$(claude_rtk_version)" != "$RTK_VERSION" ]]; then
    claude_rtk_install_binary || return 1
  fi
  claude_rtk_genuine || { bad "o rtk instalado não responde ao rtk gain"; return 1; }
  claude_exec "rtk init -g" rtk init -g --auto-patch || return 1
  [[ "$(rtk init --show </dev/null 2>/dev/null || true)" == *"[ok] Hook"* ]] \
    || { bad "o rtk init --show não confirma o hook"; return 1; }
  claude_state_record rtk binary "$(claude_rtk_version)"
  if (( preexisting )); then
    claude_state_set rtk preexisting 1
  fi
  return 0
}

claude_rtk_update() {
  if [[ "$(claude_state_get rtk preexisting)" == 1 ]]; then
    info "o rtk é o que já estava na máquina; o dev só refaz a integração"
    claude_exec "rtk init -g" rtk init -g --auto-patch
    return
  fi
  if [[ "$(claude_rtk_version)" != "$RTK_VERSION" ]]; then
    claude_rtk_install_binary || return 1
  fi
  claude_exec "rtk init -g" rtk init -g --auto-patch || return 1
  claude_state_set rtk version "$(claude_rtk_version)"
}

claude_rtk_remove() {
  if [[ -n "$(claude_rtk_bin)" ]]; then
    claude_exec "rtk init -g --uninstall" rtk init -g --uninstall || return 1
  fi
  if [[ "$(claude_state_get rtk preexisting)" != 1 ]] && claude_rtk_owned_binary; then
    rm -f "$(claude_rtk_bin)"
    rm -rf "$DEV_RUNTIME/rtk"
    ok "binário do rtk removido"
  else
    info "o rtk que já existia antes do dev fica"
  fi
}
