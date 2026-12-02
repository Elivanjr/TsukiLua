#!/usr/bin/env bash
# server.sh: sobe o Tsukimi com Turbo (sem OpenResty).
#   1. confere dependências (LuaJIT, Turbo, lsqlite3, sqlite3) e carrega ./lua_modules
#   2. aplica as migrations SQLite (idempotente, via db_migrate.sh)
#   3. para a instância anterior, se houver
#   4. sobe main.lua em segundo plano e confere /health
#
# Variáveis opcionais:
#   LUAJIT_BIN          caminho do luajit                 (padrão: luajit no PATH)
#   TSUKIMI_PORT        porta local                       (padrão: 8080)
#   TSUKIMI_BIND        endereço de escuta                (padrão: 127.0.0.1)
#   TSUKIMI_DB_PATH     arquivo SQLite                    (padrão: data/tsukimi.db)
#   LUA_PATH/LUA_CPATH  caminhos Lua; ./lua_modules é lido com `luarocks path`
set -uo pipefail

PROJECT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT="${TSUKIMI_PORT:-8080}"
BIND="${TSUKIMI_BIND:-127.0.0.1}"
export TSUKIMI_DB_PATH="${TSUKIMI_DB_PATH:-$PROJECT/data/tsukimi.db}"
PID_FILE="$PROJECT/logs/tsukimi.pid"
LOG_FILE="$PROJECT/logs/tsukimi.log"

say()  { printf "\n== %s ==\n" "$1"; }
ok()   { printf "  [OK]    %s\n" "$1"; }
warn() { printf "  [AVISO] %s\n" "$1"; }
die()  { printf "  [FALHA] %s\n" "$1"; echo "Falhou. Manda a saída inteira."; exit 1; }

cd "$PROJECT" || die "projeto não encontrado: $PROJECT"
mkdir -p logs

say "1. Dependências"
LUAJIT_BIN="${LUAJIT_BIN:-$(command -v luajit 2>/dev/null || true)}"
[[ -n $LUAJIT_BIN && -x $LUAJIT_BIN ]] || die "luajit não encontrado no PATH (defina LUAJIT_BIN)"
ok "luajit: $LUAJIT_BIN"

# Caminhos: dependências do projeto em ./lua_modules (criadas por ./setup.sh).
if [[ -d lua_modules ]] && command -v luarocks >/dev/null 2>&1; then
  eval "$(luarocks --lua-version=5.1 --tree=lua_modules path 2>/dev/null)" || true
  ok "caminhos de ./lua_modules carregados"
else
  warn "./lua_modules não existe; rode ./setup.sh"
fi

if ! "$LUAJIT_BIN" -e 'assert(require("turbo"))' >/dev/null 2>&1; then
  die "Turbo não encontrado. Instale uma vez: sudo luarocks --lua-version=5.1 install turbo"
fi
"$LUAJIT_BIN" -e 'assert(require("lsqlite3")); assert(require("etlua")); assert(require("cjson.safe")); assert(require("socket"))' >/dev/null 2>&1 \
  || die "dependências ausentes; rode ./setup.sh"
ok "turbo, lsqlite3, etlua, cjson e luasocket carregam"

command -v sqlite3 >/dev/null 2>&1 || die "sqlite3 não encontrado no PATH (necessário para db_migrate.sh)"
ok "sqlite3 disponível"

say "2. Migrations"
./db_migrate.sh || die "falha ao aplicar migrations"

say "3. Parando instância anterior, se existir"
if [[ -f $PID_FILE ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
  kill "$(cat "$PID_FILE")"; sleep 1; ok "instância anterior parada"
else
  ok "nenhuma instância anterior"
fi

say "4. Subindo Tsukimi"
TSUKIMI_PORT="$PORT" TSUKIMI_BIND="$BIND" nohup "$LUAJIT_BIN" main.lua >"$LOG_FILE" 2>&1 &
echo $! >"$PID_FILE"

say "5. Teste HTTP"
up=0
for _ in $(seq 1 15); do
  if curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then up=1; break; fi
  sleep 1
done
if ((up)); then
  ok "/health -> $(curl -fsS "http://127.0.0.1:$PORT/health")"
else
  die "servidor não respondeu em 15s; últimas linhas de $LOG_FILE:
$(tail -n 15 "$LOG_FILE" 2>/dev/null | sed 's/^/    /')"
fi

echo
echo "Tsukimi no ar em http://localhost:$PORT  (parar: kill \"\$(cat logs/tsukimi.pid)\")"
