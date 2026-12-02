#!/usr/bin/env bash
# setup.sh: prepara o ambiente do TsukiLua com LuaRocks (sem Lux).
#   - instala as dependências do rockspec em ./lua_modules
#   - instala busted (testes) na mesma árvore
#   - confere o Turbo, que é de sistema (ver nota abaixo)
#
# Pré-requisitos (Arch/CachyOS):
#   sudo pacman -S --needed luajit luarocks sqlite gcc curl unzip python
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

say()  { printf "\n== %s ==\n" "$1"; }
ok()   { printf "  [OK]    %s\n" "$1"; }
die()  { printf "  [FALHA] %s\n" "$1"; exit 1; }

say "1. Ferramentas"
command -v luarocks >/dev/null || die "luarocks não encontrado (sudo pacman -S luarocks)"
command -v luajit   >/dev/null || die "luajit não encontrado (sudo pacman -S luajit)"
command -v gcc      >/dev/null || die "gcc não encontrado (sudo pacman -S gcc)"
ok "luarocks, luajit e gcc disponíveis"

# Headers do LuaJIT: o Arch instala em /usr/include/luajit-2.1.
LUA_INCDIR="${LUA_INCDIR:-}"
if [[ -z $LUA_INCDIR ]]; then
  for candidate in /usr/include/luajit-2.1 /usr/local/include/luajit-2.1; do
    [[ -f $candidate/lua.h ]] && { LUA_INCDIR="$candidate"; break; }
  done
fi
[[ -n $LUA_INCDIR ]] || die "headers do LuaJIT não encontrados (defina LUA_INCDIR=/caminho/luajit-2.1)"
ok "headers do LuaJIT: $LUA_INCDIR"

say "2. Dependências do projeto (lua_modules/)"
luarocks --lua-version=5.1 --tree=lua_modules LUA_INCDIR="$LUA_INCDIR" \
  install --only-deps tsukilua-0.1.0-1.rockspec || die "falha ao instalar dependências"
ok "dependências em ./lua_modules"

say "3. Testes (busted, em lua_modules/)"
luarocks --lua-version=5.1 --tree=lua_modules LUA_INCDIR="$LUA_INCDIR" \
  install busted || die "falha ao instalar busted"
ok "busted em ./lua_modules/bin"

say "4. Turbo (instalação de sistema)"
if luajit -e 'assert(require("turbo"))' >/dev/null 2>&1; then
  ok "turbo encontrado no sistema"
else
  echo "  [AÇÃO]  O Turbo não está instalado. Rode uma vez:"
  echo "            ./scripts/install-turbo.sh"
  echo "          (o rock oficial falha com OpenSSL 3.x recente e GCC 14+; o script aplica a correção)"
  echo "          Depois rode ./setup.sh de novo ou ./server.sh."
  exit 1
fi

echo
echo "Ambiente pronto. Próximos passos:  ./server.sh   |   spec/run.sh   |   spec/e2e.sh"
