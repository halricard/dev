#!/usr/bin/env bash
# Plugin WordPress: provisionamento da ferramenta oficial WP-CLI.

plugin_install() {
  local target_dir="$DEV_RUNTIME/wp-cli"
  local target="$target_dir/wp-cli.phar"
  local version="${WPCLI_VERSION:-2.12.0}"

  mkdir -p "$target_dir"
  if [[ ! -f "$target" ]]; then
    local file
    file="$(download "$(url_for wpcli "$version")" "$(cache_name wpcli "$version")")"
    cp "$file" "$target"
    chmod +x "$target"
  fi

  # O atalho wp no DEV_BIN é o do núcleo, com o caminho absoluto do WP-CLI: a
  # agenda e os workers do dev rodam sem DEV_RUNTIME no ambiente.
  write_cli_shortcuts
  ok "WP-CLI $version pronto em $target"
}

plugin_remove() {
  rm -f "$DEV_BIN/wp"
  rm -rf "$DEV_RUNTIME/wp-cli"
  ok "ferramentas do WordPress removidas"
}
