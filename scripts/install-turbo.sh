#!/usr/bin/env bash
# install-turbo.sh: instala o Turbo 2.1.5 no sistema, com correção para OpenSSL 3.x recente.
#
# Por que existe: o rock oficial do Turbo (2.1-5) usa ASN1_STRING_data e
# SSL_get_peer_certificate, que saíram dos headers do OpenSSL 3.x. Com GCC 14+ a
# declaração implícita vira erro e o `luarocks install turbo` falha.
# Este script baixa o fonte, aplica um alias de compatibilidade e instala com make.
#
# Uso (como usuário normal; ele pede sudo só para a instalação final):
#   ./scripts/install-turbo.sh
set -euo pipefail

say() { printf "\n== %s ==\n" "$1"; }

# Em root (ou em CI) não precisa de sudo.
if [[ $(id -u) -eq 0 ]]; then SUDO=""; else SUDO="sudo"; fi
command -v luarocks >/dev/null || { echo "luarocks não encontrado (sudo pacman -S luarocks)"; exit 1; }
command -v unzip    >/dev/null || { echo "unzip não encontrado (sudo pacman -S unzip)"; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

say "1. Baixando o fonte do Turbo 2.1-5"
luarocks --lua-version=5.1 download --source turbo 2.1-5
unzip -q turbo-2.1-5.src.rock -d src
cd src

say "2. Aplicando compatibilidade com OpenSSL 3.x"
python3 - <<'PY'
import sys
path = "turbo/deps/turbo_ffi_wrap.c"
src = open(path, encoding="utf-8").read()
anchor = "#include <openssl/ssl.h>\n"
if "ASN1_STRING_data ASN1_STRING_get0_data" in src:
    print("  já aplicado")
    sys.exit(0)
if anchor not in src:
    sys.exit("  include de openssl/ssl.h não encontrado; versão do fonte diferente")
compat = anchor + """
/* Compatibilidade com OpenSSL 3.x recente: nomes removidos dos headers.
 * Substitutos oficiais, com o mesmo comportamento. */
#ifndef ASN1_STRING_data
#define ASN1_STRING_data ASN1_STRING_get0_data
#endif
#ifndef SSL_get_peer_certificate
#define SSL_get_peer_certificate SSL_get1_peer_certificate
#endif
"""
open(path, "w", encoding="utf-8").write(src.replace(anchor, compat, 1))
print("  alias aplicado em turbo/deps/turbo_ffi_wrap.c")
PY

say "3. Compilando e instalando (pode pedir sudo)"
cd turbo
$SUDO luarocks --lua-version=5.1 make ../turbo-2.1-5.rockspec

say "4. Conferindo"
if luajit -e 'assert(require("turbo"))' >/dev/null 2>&1; then
  echo "  [OK]    turbo carrega no LuaJIT"
else
  echo "  [FALHA] turbo instalou mas não carrega; confira o LUA_PATH do seu LuaJIT"
  exit 1
fi
