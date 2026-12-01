#!/usr/bin/env bats
# Testes do instalador e comandos de ambiente.

load helper

@test "dev install --plan executa com sucesso sem tocar no disco" {
  run dev_cmd install --plan
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"PLANO DO CORE"* ]]
  [[ "$output" == *"PHP"* ]]
  [[ "$output" == *"MySQL"* ]]
  [[ "$output" == *"apenas simulação (--plan)"* ]]
}

@test "dev versions lista componentes fixados" {
  run dev_cmd versions
  [[ "$status" -eq 0 ]]
  [[ "$output" == *"VERSÕES FIXADAS"* ]]
  [[ "$output" == *"mysql"* ]]
  [[ "$output" == *"node"* ]]
}

@test "APT_MIN inclui libcap2-bin" {
  run libraries '
    source "$DEV_ROOT/lib/install.sh"
    printf "%s\n" "${APT_MIN[@]}" | grep -x "libcap2-bin"
  '
  [[ "$status" -eq 0 ]]
}

@test "APT_MIN inclui libncurses6" {
  run libraries '
    source "$DEV_ROOT/lib/install.sh"
    printf "%s\n" "${APT_MIN[@]}" | grep -x "libncurses6"
  '
  [[ "$status" -eq 0 ]]
}

@test "apt_missing verifica tanto dependencias minimas quanto APT_BUILD_DEPS" {
  run libraries '
    source "$DEV_ROOT/lib/install.sh"
    dpkg() {
      if [[ "$2" == "gcc" || "$2" == "bison" ]]; then
        return 1
      fi
      return 0
    }
    apt-cache() { return 1; }
    missing=$(apt_missing)
    printf "%s\n" "$missing" | grep -qx "gcc"
    printf "%s\n" "$missing" | grep -qx "bison"
  '
  [[ "$status" -eq 0 ]]
}

@test "compatibilize_libs cria symlinks para dependencias ausentes com fallback de ncurses" {
  run libraries '
    source "$DEV_ROOT/lib/install.sh"
    mock_dir="$DEV_HOME/mock_mysql"
    mkdir -p "$mock_dir/bin" "$mock_dir/lib-compat"
    touch "$mock_dir/bin/mysql"
    chmod +x "$mock_dir/bin/mysql"

    ldd() {
      echo "libncurses.so.6 => not found"
    }
    ls() {
      local arg
      for arg in "$@"; do
        if [[ "$arg" == *"/libncursesw.so."* ]]; then
          echo "/usr/lib/x86_64-linux-gnu/libncursesw.so.6.6"
          return 0
        fi
      done
      return 1
    }

    compatibilize_libs "$mock_dir"
    [[ -L "$mock_dir/lib-compat/libncurses.so.6" ]]
  '
  [[ "$status" -eq 0 ]]
}

@test "set_mysql_root_password detecta erro de biblioteca do mysql" {
  run libraries '
    source "$DEV_ROOT/lib/config.sh"
    config_set MYSQL_PASSWORD "testpass"
    prefix="$(mysql_prefix)"
    mkdir -p "$prefix/bin"
    cat > "$prefix/bin/mysql" << "EOF"
#!/usr/bin/env bash
echo "error while loading shared libraries: libncurses.so.6: cannot open shared object file" >&2
exit 127
EOF
    chmod +x "$prefix/bin/mysql"

    set_mysql_root_password
  '
  [[ "$status" -ne 0 ]]
  [[ "$output" == *"o cliente mysql falhou por falta de bibliotecas dinâmicas"* ]]
}

@test "dev doctor alerta quando cliente mysql tem bibliotecas ausentes" {
  run libraries '
    source "$DEV_ROOT/lib/doctor.sh"
    source "$DEV_ROOT/lib/runtime.sh"
    prefix="$(mysql_prefix)"
    mkdir -p "$prefix/bin"
    cat > "$prefix/bin/mysql" << "EOF"
#!/usr/bin/env bash
exit 127
EOF
    chmod +x "$prefix/bin/mysql"
    cmd_doctor
  '
  [[ "$output" == *"cliente com bibliotecas ausentes"* ]]
}

@test "dev doctor diagnostica presenca e ausencia de build-tools" {
  run libraries '
    source "$DEV_ROOT/lib/doctor.sh"
    source "$DEV_ROOT/lib/runtime.sh"
    mkdir -p "$DEV_RUNTIME"
    missing_build_deps() { echo "gcc"; echo "make"; }
    confirm() { return 1; }
    IGNORE="runtime.sh" cmd_doctor
  '
  [[ "$output" == *"build-tools"* ]]
  [[ "$output" == *"faltam 2 ferramenta(s) de compilação"* ]]

  run libraries '
    source "$DEV_ROOT/lib/doctor.sh"
    source "$DEV_ROOT/lib/runtime.sh"
    mkdir -p "$DEV_RUNTIME"
    missing_build_deps() { :; }
    IGNORE="runtime.sh" cmd_doctor
  '
  [[ "$output" == *"build-tools"* ]]
  [[ "$output" == *"ferramentas de compilação presentes"* ]]
}

@test "dev doctor instala build-tools quando o usuario confirma" {
  run libraries '
    source "$DEV_ROOT/lib/doctor.sh"
    source "$DEV_ROOT/lib/runtime.sh"
    mkdir -p "$DEV_RUNTIME"
    missing_count=1
    missing_build_deps() { (( missing_count == 0 )) || echo gcc; }
    confirm() { return 0; }
    sudo() { echo "sudo $*"; missing_count=0; }
    IGNORE="runtime.sh" cmd_doctor
  '
  [[ "$output" == *"sudo apt-get install -y gcc"* ]]
  [[ "$output" == *"ferramentas de compilação instaladas"* ]]
  [[ "$output" != *"faltam 1 ferramenta(s) de compilação"* ]]
}

@test "dev doctor oferece build-tools mesmo com nada instalado" {
  run libraries '
    source "$DEV_ROOT/lib/doctor.sh"
    source "$DEV_ROOT/lib/runtime.sh"
    missing_build_deps() { echo gcc; }
    confirm() { echo "perguntou"; return 1; }
    IGNORE="runtime.sh" cmd_doctor
  '
  [ "$status" -ne 0 ]
  [[ "$output" == *"nada instalado"* ]]
  [[ "$output" == *"perguntou"* ]]
  [[ "$output" == *"faltam 1 ferramenta(s) de compilação"* ]]
}

@test "install_php_runtime nao compila quando o tarball e aceito" {
  run libraries '
    source "$DEV_ROOT/lib/install.sh"
    install_runtime() { echo "install_runtime $*"; }
    compile_runtime() { echo "compile_runtime $*"; }
    install_php_runtime 8.4
  '
  [ "$status" -eq 0 ]
  [[ "$output" != *"compile_runtime"* ]]
}

@test "install_php_runtime compila a serie quando o tarball e recusado e o usuario aceita" {
  run libraries '
    source "$DEV_ROOT/lib/install.sh"
    install_runtime() { return 1; }
    confirm() { return 0; }
    compile_runtime() { echo "compile_runtime $*"; }
    install_php_runtime
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"compile_runtime php 8.5"* ]]
}

@test "install_php_runtime falha sem compilar quando o usuario recusa" {
  run libraries '
    source "$DEV_ROOT/lib/install.sh"
    install_runtime() { return 1; }
    confirm() { return 1; }
    compile_runtime() { echo "compile_runtime $*"; }
    install_php_runtime 8.4
  '
  [ "$status" -ne 0 ]
  [[ "$output" != *"compile_runtime"* ]]
}

@test "has_net_bind_capability detecta presenca e ausencia de capability" {
  run libraries '
    source "$DEV_ROOT/lib/runtime.sh"
    temp_bin="$DEV_HOME/mock_nginx"
    touch "$temp_bin"

    getcap() { echo "$1"; }
    ! has_net_bind_capability "$temp_bin" || exit 1

    getcap() { echo "$1 cap_net_bind_service=ep"; }
    has_net_bind_capability "$temp_bin" || exit 1
  '
  [[ "$status" -eq 0 ]]
}

@test "grant_net_bind_capability enfileira comando em PENDING quando sudo restrito" {
  run libraries '
    source "$DEV_ROOT/lib/runtime.sh"
    temp_bin="$DEV_HOME/mock_nginx"
    touch "$temp_bin"
    PENDING=()
    setcap() { return 1; }
    grant_net_bind_capability "$temp_bin" || true
    [[ "${#PENDING[@]}" -eq 1 ]] || exit 1
    [[ "${PENDING[0]}" == *"sudo setcap"* ]] || exit 1
  '
  [[ "$status" -eq 0 ]]
}

@test "dev doctor alerta quando nginx nao tem capability" {
  run libraries '
    source "$DEV_ROOT/lib/doctor.sh"
    source "$DEV_ROOT/lib/runtime.sh"
    mkdir -p "$(runtime_dir nginx)"
    runtime_sha256 nginx > "$(runtime_dir nginx)/.installed"
    getcap() { echo "$1"; }
    cmd_doctor
  '
  [[ "$output" == *"nginx sem permissão para portas 80/443"* ]]
}

@test "dev fix restaura capability do nginx com -f" {
  run libraries '
    source "$DEV_ROOT/lib/fix.sh"
    source "$DEV_ROOT/lib/runtime.sh"
    prefix="$(nginx_prefix)"
    mkdir -p "$prefix/sbin"
    touch "$prefix/sbin/nginx"
    has_net_bind_capability() { return 1; }
    sudo() { return 0; }
    # Só a capability do nginx está em teste: nenhuma porta conta como ocupada,
    # para o -f nunca encerrar processo nenhum.
    port_busy() { return 1; }
    cmd_fix -f
  '
  [[ "$output" == *"permissão 80/443 restaurada no nginx"* ]]
}

@test "dev doctor diz qual runtime antigo está instalado e qual o dev fixa" {
  run libraries '
    source "$DEV_ROOT/lib/doctor.sh"
    source "$DEV_ROOT/lib/runtime.sh"
    for dir in php/8.5.1 php/8.4.1 nginx/1.30.1; do
      mkdir -p "$DEV_RUNTIME/$dir"
      echo velho > "$DEV_RUNTIME/$dir/.installed"
    done
    missing_build_deps() { :; }
    IGNORE="runtime.sh" cmd_doctor
  '
  [[ "$output" == *"PHP        8.5.1 instalado; o dev fixa o $(cd "$ROOT" && bash -c "source runtimes/manifest.sh; echo \$PHP_RUNTIME_VERSION")"* ]]
  [[ "$output" == *"PHP 8.4    8.4.1 instalado; o dev fixa o 8.4."* ]]
  [[ "$output" == *"nginx      1.30.1 instalado; o dev fixa o"* ]]
  [[ "$output" == *"install   traz o"* ]]
  [[ "$output" != *"não instalado"* ]]
}
