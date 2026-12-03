#!/usr/bin/env bash
# Azure CLI com a extensão azure-devops, para o dev pr abrir pull requests no
# Azure DevOps. O dev instala o az, quando falta, pelo repositório apt da
# Microsoft (packages.microsoft.com), o que pede sudo, e acrescenta a extensão.
# O login é sempre manual: az login --use-device-code --allow-no-subscriptions
# (o código vai no navegador do Windows; a conta do Azure DevOps costuma ter só
# acesso ao tenant, sem assinatura) ou um PAT em AZURE_DEVOPS_EXT_PAT. Um az
# que já existia nunca é removido.

CLAUDE_AZ_KEYRING="/etc/apt/keyrings/microsoft.gpg"
CLAUDE_AZ_LIST="/etc/apt/sources.list.d/azure-cli.sources"
CLAUDE_AZ_EXTENSION="azure-devops"
CLAUDE_AZ_LOGIN="az login --use-device-code --allow-no-subscriptions"
# Recurso do Azure DevOps no Entra ID: pedir um token para ele valida o login. O
# az account show só lê a conta guardada e passa com um token revogado.
CLAUDE_AZ_RESOURCE="499b84ac-1321-427f-aa17-267ca6975798"

claude_az_title() { printf 'AZURE CLI\n'; }

claude_az_version() { az version --query '"azure-cli"' -o tsv </dev/null 2>/dev/null || true; }

claude_az_extension_version() {
  az extension show --name "$CLAUDE_AZ_EXTENSION" --query version -o tsv </dev/null 2>/dev/null || true
}

# Logado pela conta (az login), com um token que o Azure DevOps aceita, ou por
# um PAT do Azure DevOps.
claude_az_logged_in() {
  [[ -n "${AZURE_DEVOPS_EXT_PAT:-}" ]] && return 0
  az account get-access-token --resource "$CLAUDE_AZ_RESOURCE" -o none </dev/null >/dev/null 2>&1
}

claude_az_check() {
  if ! has az; then
    CHECK_STATE="missing"
    return 0
  fi
  local version extension
  version="$(claude_az_version)"
  extension="$(claude_az_extension_version)"
  if [[ -z "$extension" ]]; then
    CHECK_STATE="missing"
    CHECK_DETAIL="az $version, sem a extensão $CLAUDE_AZ_EXTENSION"
  elif claude_az_logged_in; then
    CHECK_STATE="ok"
    CHECK_DETAIL="az $version, $CLAUDE_AZ_EXTENSION $extension, autenticado"
  else
    CHECK_STATE="action"
    CHECK_DETAIL="az $version, $CLAUDE_AZ_EXTENSION $extension, sem login ou com o login expirado"
    CHECK_HINT="faça o login no terminal: $CLAUDE_AZ_LOGIN"
  fi
}

claude_az_plan() {
  has az || info "az: repositório apt da Microsoft e pacote azure-cli (pede sudo; o pacote é grande)"
  [[ -n "$(claude_az_extension_version)" ]] || info "az: extensão $CLAUDE_AZ_EXTENSION"
}

claude_az_install() {
  if has az; then
    claude_recorded az || { claude_state_record az existing; claude_state_set az preexisting 1; }
  else
    claude_az_apt || return 1
  fi
  if [[ -z "$(claude_az_extension_version)" ]]; then
    claude_exec "extensão $CLAUDE_AZ_EXTENSION" \
      az extension add --name "$CLAUDE_AZ_EXTENSION" --only-show-errors || return 1
    claude_state_set az extension 1
  fi
  claude_az_logged_in || hint "faça o login no terminal: $CLAUDE_AZ_LOGIN"
  return 0
}

claude_az_apt() {
  has apt-get || {
    bad "sem apt: instale o az pelo método da sua distribuição — https://learn.microsoft.com/cli/azure/install-azure-cli"
    return 1
  }
  info "o az vem do repositório apt da Microsoft; o apt pede sudo e o pacote passa de 1 GB instalado"
  claude_confirm "adicionar o repositório e instalar o azure-cli?" || { bad "az não instalado"; return 1; }
  local key codename
  key="$(scratch)/microsoft.asc"
  curl -fsSL -o "$key" https://packages.microsoft.com/keys/microsoft.asc \
    || { bad "não consegui baixar a chave do repositório da Microsoft"; return 1; }
  codename="$(. /etc/os-release && printf '%s' "${VERSION_CODENAME:-}")"
  [[ -n "$codename" ]] || { bad "não consegui ler a versão da distribuição em /etc/os-release"; return 1; }
  sudo mkdir -p -m 755 /etc/apt/keyrings || return 1
  gpg --dearmor < "$key" | sudo tee "$CLAUDE_AZ_KEYRING" >/dev/null || return 1
  sudo chmod go+r "$CLAUDE_AZ_KEYRING" || return 1
  printf 'Types: deb\nURIs: https://packages.microsoft.com/repos/azure-cli/\nSuites: %s\nComponents: main\nArchitectures: %s\nSigned-by: %s\n' \
    "$codename" "$(dpkg --print-architecture)" "$CLAUDE_AZ_KEYRING" \
    | sudo tee "$CLAUDE_AZ_LIST" >/dev/null || return 1
  sudo apt-get update && sudo apt-get install -y azure-cli || return 1
  claude_state_record az apt
  ok "az $(claude_az_version)"
}

claude_az_update() {
  info "o az se atualiza pelo apt (sudo apt upgrade azure-cli)"
  [[ -n "$(claude_az_extension_version)" ]] || { claude_az_install; return; }
  claude_exec "extensão $CLAUDE_AZ_EXTENSION" \
    az extension update --name "$CLAUDE_AZ_EXTENSION" --only-show-errors || true
}

claude_az_remove() {
  if [[ "$(claude_state_get az extension)" == 1 && -n "$(claude_az_extension_version)" ]]; then
    claude_exec "remover a extensão $CLAUDE_AZ_EXTENSION" \
      az extension remove --name "$CLAUDE_AZ_EXTENSION" --only-show-errors || return 1
  fi
  if [[ "$(claude_state_get az preexisting)" == 1 || "$(claude_state_get az method)" != apt ]]; then
    info "o az que já existia antes do dev fica"
    return 0
  fi
  claude_confirm "remover o pacote azure-cli e o repositório apt dele?" || { info "az mantido"; return 0; }
  sudo apt-get remove -y azure-cli && sudo rm -f "$CLAUDE_AZ_LIST" "$CLAUDE_AZ_KEYRING"
}
