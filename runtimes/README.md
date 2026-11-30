# O runtime próprio do wdev: o PHP e o nginx que vêm prontos, sem compilação no
# install.
#
# Este diretório é mídia de instalação, e vai para o git de propósito: o clone
# já traz o runtime, e o install só extrai. Quem quiser regerar roda
# tools/build-runtimes.sh numa máquina com as ferramentas de build.

## O que o tarball precisa conter

O do nginx **não é só o binário**. O `nginx.conf` que o wdev gera inclui, por
caminho absoluto, arquivos de dados que vêm na distribuição do nginx:

| Arquivo | Quem usa |
|---|---|
| `conf/mime.types` | o `http {}` do `nginx.conf` gerado |
| `conf/fastcgi_params` | todo vhost com PHP |
| `logs/` (diretório) | o próprio nginx, que abre o error log do prefixo antes de ler a configuração |

Um tarball só com `sbin/nginx` instala sem reclamar e falha na primeira subida,
com `[emerg] open() ".../conf/mime.types" failed`. Aconteceu, e o
`tools/build-runtimes.sh` foi corrigido para empacotar o `conf/` inteiro — menos
o `nginx.conf` oficial, porque quem gera a configuração é o wdev.

## O que tem aqui

| Arquivo | O que é |
|---|---|
| `manifest.sh` | versão, nome do arquivo, sha256 e (opcional) URL de cada runtime. Fonte única da verdade: `wdev versions` e `lib/runtime.sh` leem daqui |
| `SHA256SUMS` | os mesmos hashes, no formato do `sha256sum -c`, para conferir à mão |
| `php/` | um tarball por série do PHP (CLI + FPM): a **8.5**, padrão, e a **8.4**, a mais alta que o Moodle aceita — uns 34 MB cada, sem SQLite |
| `nginx/` | tarball do nginx — **2,8 MB**, estático, com OpenSSL, PCRE2 e zlib embutidos |

Os dois vão para o git de propósito: é o que faz o `git clone` já trazer o
ambiente, sem compilar nada. O preço é o tamanho do clone, e ele está explicado
abaixo.

## Como o install usa isto

`lib/runtime.sh` procura o tarball primeiro **aqui**; se ele não estiver, baixa
da URL do manifesto, conferindo o sha256. Depois extrai para
`~/.wdev/runtime/<componente>/<versão>/`, valida que o binário responde e que as
extensões prometidas pelo manifesto estão todas lá — e que o SQLite **não** está
(o wdev não oferece SQLite, e um binário que o trouxesse daria a impressão
contrária).

## Como regerar

```bash
tools/build-runtimes.sh php 8.5  # PHP 8.5.x estático, com FPM (padrão do dev); reescreve manifest.sh e SHA256SUMS
tools/build-runtimes.sh php 8.4  # PHP 8.4.x estático, com FPM (Moodle); reescreve SHA256SUMS
tools/build-runtimes.sh nginx    # nginx estático, com OpenSSL, PCRE2 e zlib embutidos; reescreve manifest.sh e SHA256SUMS
```

Requisitos, uma vez só, na máquina que builda (não em quem instala). O `dev doctor`,
o `dev install` e o próprio script se oferecem para instalá-los:

```
gcc g++ make autoconf automake libtool bison re2c flex autopoint cmake pkg-config
```

O PHP usa o [static-php-cli](https://static-php.dev) (`spc`), na versão fixada no
próprio script (`SPC_VERSION`, hoje 2.8.5). O 2.8.5 compila até o PHP 8.5; o 8.6
só entra com o `spc` 3, que troca o gcc pelo zig e mudou a linha de comando. Ele baixa as fontes, monta as bibliotecas como estáticas e linka
um PHP que não depende de biblioteca do sistema. O alvo é **glibc**, e não musl,
para não exigir o toolchain musl instalado em `/usr/local/musl` (que precisa de
root) — o `spc` também quer o `pkg-config` isolado dele, que se instala sem root
com `spc install-pkg pkg-config`.

O build leva uns 20 minutos, e o resultado fica em
`/var/tmp/wdev-runtimes/php-<versão>/buildroot/bin/`: é de lá que o script colhe
`php` e `php-fpm`.

O nginx é compilado pelo próprio script (`build_nginx_runtime`), estático
inclusive na glibc, com OpenSSL, PCRE2 e zlib embutidos. As versões e o sha256 de
cada fonte ficam no topo do `tools/build-runtimes.sh` (`NGINX_SOURCE_VERSION`,
`NGINX_OPENSSL_VERSION`, `NGINX_PCRE2_VERSION`, `NGINX_ZLIB_VERSION`). O nginx
publica só a assinatura PGP: ao subir a versão, confira o `.asc` com as chaves de
https://nginx.org/en/pgp_keys.html antes de fixar o sha256 do tarball. A linha
seguida é a estável (1.30.x), que recebe as correções de segurança.

Ao subir a versão do PHP: mude o número da série em `resolve_php_version`
(`tools/build-runtimes.sh`) e em `runtime_version` (`lib/runtime.sh`), rode o
build e abra um PR com o tarball, o `manifest.sh` e o `SHA256SUMS` novos. **Nada
se atualiza sozinho** — é o número fixado no git que faz a máquina de todo mundo
ser a mesma.

O script compila exatamente a versão fixada e recusa empacotar um binário que
informe outra versão. O install repete a conferência, com o `php` e o `php-fpm`
extraídos. Por isso, **nunca renomeie um tarball para subir de versão**: o nome
não traz a correção de segurança, e o install recusa o arquivo.

## A glibc, e por que ela é a única exigência

O PHP sai **estático em tudo o que é de terceiros**: OpenSSL, ICU, curl, libxml2,
gd, zip, sodium e o resto estão dentro do binário — `ldd` mostra só `libc`,
`libm`, `libstdc++` e `libgcc`. A glibc é o único pedaço que continua vindo do
sistema, e por isso o binário exige uma versão mínima dela (hoje **2.38**: Ubuntu
24.04 é 2.39, Debian 13 é 2.41, Ubuntu 22.04 é 2.35 e **não** roda).

O `manifest.sh` declara essa versão em `PHP_RUNTIME_GLIBC`, e o build recusa um
binário que exija mais do que ela. O `install` confere a exigência real de cada
binário — a mensagem diz o que fazer, em vez de "não executa".

Para servir um time em distribuições mais antigas, quem mantém roda o script na
**mais antiga** delas e commita o tarball gerado: o binário construído numa glibc
2.35 roda em qualquer 2.35 ou mais nova.

Numa máquina mais nova que a glibc do manifesto (um Ubuntu 26.04, com glibc 2.43,
por exemplo), o build do PHP é recusado: os cabeçalhos da glibc dela fazem o
binário pedir símbolos novos (`cfsetispeed@GLIBC_2.42`,
`__memset_explicit_chk@GLIBC_2.43`). Compile então dentro de um Ubuntu 24.04
(glibc 2.39), sem root, com o `bwrap` e a imagem `ubuntu-base`:

```bash
R=/var/tmp/wdev-rootfs-2404
curl -LO https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.5-base-amd64.tar.gz
# confira o sha256 com o SHA256SUMS da mesma pasta antes de extrair
mkdir -p "$R/work" && unshare -r tar -xzpf ubuntu-base-24.04.5-base-amd64.tar.gz -C "$R"
in_rootfs() {
  bwrap --bind "$R" / --dev /dev --proc /proc --tmpfs /tmp \
    --ro-bind /etc/resolv.conf /etc/resolv.conf --bind "$PWD" /work --bind /var/tmp /var/tmp \
    --unshare-user --uid 0 --gid 0 --unshare-pid --setenv HOME /root \
    --setenv TAR_OPTIONS --no-same-owner --setenv DEBIAN_FRONTEND noninteractive "$@"
}
in_rootfs apt-get -o APT::Sandbox::User=root update
in_rootfs apt-get -o APT::Sandbox::User=root install -y --no-install-recommends \
  gcc g++ make autoconf automake libtool bison re2c flex autopoint cmake pkg-config \
  xz-utils bzip2 curl ca-certificates git patch perl unzip file
in_rootfs env WDEV_BUILD_DIR=/var/tmp/wdev-runtimes-2404 bash -c 'cd /work && tools/build-runtimes.sh php 8.5'
```

O `spc` consulta a API do GitHub para achar as fontes, que aceita 60 consultas
por hora sem login; dois builds seguidos esgotam. Exporte `GITHUB_TOKEN` antes do
build, ou copie a pasta `downloads/` (com o `.lock.json`) de um build anterior: as
fontes não dependem da distribuição. O nginx não precisa disso, porque sai
estático também na glibc.

## Sobre o tamanho

34 MB de PHP comprimido assusta quem esperava os ~10 MB de um PHP linkado contra
as bibliotecas do sistema — e é a mesma troca: aquele depende de `libicu74`,
`libssl3` e companhia existirem na máquina, este não depende de nada.

Quem quiser um clone menor tem uma alavanca só: tirar `intl` da lista
`PHP_EXTENSIONS` do `tools/build-runtimes.sh` e regerar. O ICU é de longe a maior
biblioteca embutida, e o WordPress **não** o exige — o custo é plugin que formata
moeda ou data por locale reclamar. A troca está registrada aqui para não ser
redescoberta no meio de um `git clone` lento.

## Licenças

O PHP é distribuído sob a PHP License 3.01 e o nginx sob a licença BSD de 2
cláusulas; os dois permitem redistribuição do binário. As licenças das
bibliotecas linkadas estaticamente saem em `tools/build-runtimes.sh --licenses`
(o próprio `spc` as lista), e devem acompanhar qualquer redistribuição.
