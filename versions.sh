#!/usr/bin/env bash
# Versões fixadas. Este arquivo vai para o git e garante que todo o time
# execute exatamente o mesmo ambiente.
#
# O PHP e o nginx vêm pré-compilados de runtimes/manifest.sh com sha256 fixado.
# Este arquivo fixa os binários oficiais baixados e portas padrão.

DEV_VERSION="0.1.0-dev"

# Binários oficiais e ferramentas utilitárias
MYSQL_VERSION="8.4.9"        # LTS; https://dev.mysql.com/downloads/mysql/
NODE_VERSION="24.22.1"       # linha LTS; https://nodejs.org/dist/
COMPOSER_VERSION="2.10.3"    # https://getcomposer.org/download/
MAILPIT_VERSION="1.31.3"     # https://github.com/axllent/mailpit/releases
ADMINER_VERSION="6.1.1"      # https://github.com/vrana/adminer/releases
MKCERT_VERSION="1.4.4"       # https://github.com/FiloSottile/mkcert/releases

# Versões de ferramentas e instaladores usados pelos plugins
WPCLI_VERSION="2.12.0"       # Plugin WordPress; https://github.com/wp-cli/wp-cli/releases
# A versão do WordPress e a do Moodle são de cada projeto: o dev new e o dev up
# as gravam no dev.conf (WORDPRESS_VERSION, MOODLE_VERSION e MOODLE_COMMIT).
MOODLE_BRANCH="503"          # Branch dos projetos Moodle novos (Moodle 5.3)
LARAVEL_INSTALLER="5.32.0"   # Plugin Laravel; instalador oficial via Composer

# Padrões de código do dev lint, instalados sob demanda em ~/.dev/runtime/lint
# quando o projeto não traz o próprio PHP_CodeSniffer. O núcleo do Moodle e do
# WordPress não é tocado.
PHPCS_VERSION="3.13.6"           # https://github.com/PHPCSStandards/PHP_CodeSniffer/releases (o WPCS ainda não aceita a 4)
MOODLE_CS_VERSION="3.9.2"        # https://github.com/moodlehq/moodle-cs/releases
WPCS_VERSION="3.4.1"             # https://github.com/WordPress/WordPress-Coding-Standards/releases

# Navegador das suítes de teste, instalado sob demanda (dev browser install).
# O Chrome for Testing não publica sha256; os valores abaixo foram conferidos no download.
CHROME_VERSION="157.0.8103.38"   # https://googlechromelabs.github.io/chrome-for-testing/
CHROME_SHA256="8cdeb344e9b2cefe59f4aea8d1d93d5d93054c03cde217665c16fc1f62e72a66"
CHROMEDRIVER_SHA256="329525fa0bf02be19794de1e9475772ef64695e0456f142888bd70df3147dc1e"

# Ferramentas de IA do Claude Code (dev claude install). Os plugins do marketplace
# oficial (Context7) seguem a versão que o marketplace fixa; o resto
# fica fixado aqui. Ao subir uma versão, o dev claude update a aplica.
RTK_VERSION="1.3.0"              # https://github.com/rtk-ai/rtk/releases (checksums.txt da release)
RTK_SHA256_X86_64="cdef84131115926a1a9c42aa4ec24cdadfac430d757f90424d3c07876aa83163"
RTK_SHA256_AARCH64="82c3f2e3e60dc11f7e2c55656ca262fd52108ebe521f5cd3cae90c6a17691dc9"
IMPECCABLE_VERSION="4.13.0"      # https://www.npmjs.com/package/impeccable
SKILLS_CLI_VERSION="1.9.1"       # https://www.npmjs.com/package/skills (instala as skills do Caveman)
CAVEMAN_VERSION="v5.1.0"         # https://github.com/JuliusBrussee/caveman/releases
CAVEMAN_SKILLS="caveman ultracave megacave"   # só as skills de voz; os hooks do dev ligam o modo em toda sessão
PLAYWRIGHT_MCP_VERSION="0.0.86"  # https://www.npmjs.com/package/@playwright/mcp

# Portas padrão.
# Portas altas para serviços auxiliares evitam colisão com instâncias do sistema.
HTTP_PORT="80"
HTTPS_PORT="443"
MYSQL_PORT="13306"
SMTP_PORT="11025"
MAILPIT_UI_PORT="18025"
CHROMEDRIVER_PORT="14444"
