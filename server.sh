#!/usr/bin/env bash
# server.sh: sobe o Tsukimi.
#   1. confere dependências (OpenResty, LuaJIT, lsqlite3)
#   2. cria o segredo local de sessão se ainda não existir
#   3. aplica as migrations SQLite (idempotente, via db_migrate.sh)
#   4. gera nginx.conf com logs e temporários dentro do projeto
#   5. sobe o OpenResty e confere /health
#
# Variáveis opcionais:
#   OPENRESTY        caminho do binário openresty        (padrão: no PATH ou /opt/openresty/bin/openresty)
#   OPENRESTY_LUALIB diretório lualib do OpenResty        (padrão: busca em /opt/openresty/lualib e /usr/local/openresty/lualib)
#   LUAJIT_BIN       caminho do luajit                    (padrão: luajit no PATH)
#   TSUKIMI_PORT     porta local                          (padrão: 8080)
#   TSUKIMI_DB_PATH  arquivo SQLite                       (padrão: data/tsukimi.db)
#   TSUKIMI_SECRET_FILE  segredo de sessão                (padrão: ~/.config/tsukimi/app.secret)
set -uo pipefail

PROJECT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT="${TSUKIMI_PORT:-8080}"
fails=0

say()  { printf "\n== %s ==\n" "$1"; }
ok()   { printf "  [OK]    %s\n" "$1"; }
warn() { printf "  [AVISO] %s\n" "$1"; }
fail() { printf "  [FALHA] %s\n" "$1"; fails=$((fails + 1)); }
die()  { fail "$1"; echo "Falhou. Manda a saída inteira."; exit 1; }

cd "$PROJECT" || die "projeto não encontrado: $PROJECT"

say "1. Dependências"
OPENRESTY="${OPENRESTY:-$(command -v openresty 2>/dev/null || true)}"
[[ -z $OPENRESTY && -x /opt/openresty/bin/openresty ]] && OPENRESTY=/opt/openresty/bin/openresty
if [[ -n $OPENRESTY && -x $OPENRESTY ]]; then ok "openresty: $OPENRESTY"; else die "OpenResty não encontrado. Instale ou defina OPENRESTY=/caminho/openresty"; fi

# Procura o lualib do OpenResty em locais comuns; OPENRESTY_LUALIB tem prioridade.
OR_LIB=""
for candidate in "${OPENRESTY_LUALIB:-}" /opt/openresty/lualib /usr/local/openresty/lualib /usr/share/openresty/lualib; do
  if [[ -n $candidate && -f $candidate/resty/core.lua ]]; then OR_LIB="$candidate"; break; fi
done
[[ -n $OR_LIB ]] || die "resty/core.lua não encontrado (tentei /opt/openresty/lualib e /usr/local/openresty/lualib). Defina OPENRESTY_LUALIB=/caminho/lualib"
ok "lualib: $OR_LIB"

LUAJIT_BIN="${LUAJIT_BIN:-$(command -v luajit 2>/dev/null || true)}"
[[ -n $LUAJIT_BIN && -x $LUAJIT_BIN ]] || die "luajit não encontrado no PATH (defina LUAJIT_BIN)"
ok "luajit: $LUAJIT_BIN"

if ! command -v sqlite3 >/dev/null 2>&1; then die "sqlite3 não encontrado no PATH (necessário para db_migrate.sh)"; fi
ok "sqlite3 disponível"

say "2. Segredo local"
SECRET_FILE="${TSUKIMI_SECRET_FILE:-$HOME/.config/tsukimi/app.secret}"
if [[ ! -f $SECRET_FILE ]]; then
  mkdir -p "$(dirname "$SECRET_FILE")"
  command -v openssl >/dev/null 2>&1 || die "OpenSSL é necessário para criar o segredo local"
  openssl rand -hex 32 >"$SECRET_FILE"
  ok "segredo criado em $SECRET_FILE"
fi
chmod 600 "$SECRET_FILE" 2>/dev/null || warn "não consegui ajustar permissão de $SECRET_FILE"
export TSUKIMI_SECRET_FILE="$SECRET_FILE"
export TSUKIMI_DB_PATH="${TSUKIMI_DB_PATH:-$PROJECT/data/tsukimi.db}"

say "3. Migrations"
if ./db_migrate.sh; then ok "banco em dia: $TSUKIMI_DB_PATH"; else die "falha ao aplicar migrations"; fi

say "4. Caminhos Lua"
# Lux é opcional: se existir, usa a árvore LuaJIT dele; senão, usa LUA_PATH/LUA_CPATH do ambiente.
if command -v lx >/dev/null 2>&1; then
  eval "$(lx --lua-version jit path 2>/dev/null | grep -E '^export LUA_(C)?PATH=')" || true
  ok "caminhos do Lux carregados"
else
  warn "lx não encontrado; usando LUA_PATH/LUA_CPATH do ambiente"
fi
"$LUAJIT_BIN" -e 'assert(require("lsqlite3"))' >/dev/null 2>&1 || die "lsqlite3 não carrega; rode: lx --lua-version jit sync"
ok "lsqlite3 carregável"

say "5. Parando servidor anterior, se existir"
mkdir -p logs
if [[ -f logs/nginx.pid ]] && kill -0 "$(cat logs/nginx.pid)" 2>/dev/null; then
  kill "$(cat logs/nginx.pid)"; sleep 1; ok "servidor anterior parado"
else
  ok "nenhum servidor anterior"
fi

say "6. Gerando nginx.conf"
mkdir -p static/covers/cache logs/client_body_temp
cat >nginx.conf <<CONF
worker_processes 1;
error_log logs/error.log notice;
pid logs/nginx.pid;

events {
  worker_connections 1024;
}

env TSUKIMI_SECRET_FILE;
env TSUKIMI_DB_PATH;
env TSUKIMI_COVER_CACHE;
env TSUKIMI_ANILIST_URL;
env TSUKIMI_COVER_INTERVAL;
env TSUKIMI_USER_AGENT;

http {
  access_log logs/access.log;
  client_body_temp_path logs/client_body_temp;
  lua_package_path './?.lua;./?/init.lua;$OR_LIB/?.lua;$OR_LIB/?/init.lua;${LUA_PATH:-};';
  lua_package_cpath '$OR_LIB/?.so;${LUA_CPATH:-};';
  lua_code_cache off;

  server {
    listen 127.0.0.1:$PORT;

    location / {
      default_type text/html;
      content_by_lua_block {
        require("lapis").serve("app")
      }
    }

    location /static/ {
      types { image/png png; image/svg+xml svg; image/jpeg jpg jpeg; text/css css; application/javascript js; }
      alias static/;
    }

    location = /favicon.ico {
      default_type image/png;
      alias static/images/favicon.png;
    }
  }
}
CONF
ok "nginx.conf gerado (porta $PORT)"

say "7. Subindo servidor"
"$OPENRESTY" -p "$PROJECT" -c nginx.conf || die "OpenResty não iniciou; veja logs/error.log"

say "8. Teste HTTP"
up=0
for _ in $(seq 1 15); do
  if curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then up=1; break; fi
  sleep 1
done
if ((up)); then
  ok "/health -> $(curl -fsS "http://127.0.0.1:$PORT/health")"
else
  fail "servidor não respondeu em 15s"
  echo "  últimas linhas do error.log:"
  tail -n 15 logs/error.log 2>/dev/null | sed 's/^/    /'
  exit 1
fi

echo
echo "Tsukimi no ar em http://localhost:$PORT  (parar: kill \"\$(cat logs/nginx.pid)\")"
