#!/usr/bin/env bash
# server.sh: gera nginx.conf com logs e temporários dentro do projeto,
# aponta os caminhos Lua (Lux e lualib do OpenResty) e sobe o servidor.
set -uo pipefail

PROJECT="${PROJECT:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
OPENRESTY="${LAPIS_OPENRESTY:-/opt/openresty/bin/openresty}"
OR_LIB="${OPENRESTY_LUALIB:-/opt/openresty/lualib}"
PORT=8080
fails=0
say() { printf "\n== %s ==\n" "$1"; }
ok() { printf "  [OK]    %s\n" "$1"; }
warn() { printf "  [AVISO] %s\n" "$1"; }
fail() {
  printf "  [FALHA] %s\n" "$1"
  fails=$((fails + 1))
}

cd "$PROJECT" || {
  echo "Projeto não encontrado: $PROJECT"
  exit 1
}

SECRET_FILE="${TSUKIMI_SECRET_FILE:-$HOME/.config/tsukimi/app.secret}"
export TSUKIMI_SECRET_FILE="$SECRET_FILE"
export TSUKIMI_DB_PATH="${TSUKIMI_DB_PATH:-$PROJECT/data/tsukimi.db}"
if [[ ! -f $SECRET_FILE ]]; then
  mkdir -p "$(dirname "$SECRET_FILE")"
  if ! command -v openssl >/dev/null 2>&1; then
    echo "OpenSSL é necessário para criar o segredo local de sessão."
    exit 1
  fi
  openssl rand -hex 32 >"$SECRET_FILE"
  chmod 600 "$SECRET_FILE"
  echo "Segredo local criado em $SECRET_FILE"
fi
if ! chmod 600 "$SECRET_FILE" 2>/dev/null; then
  if [[ "$(stat -c '%a' "$SECRET_FILE" 2>/dev/null || echo 0)" != "600" ]]; then
    echo "Não foi possível garantir permissão privada em $SECRET_FILE."
    exit 1
  fi
fi

say "1. OpenResty e lualib"
if [[ -x $OPENRESTY ]]; then ok "$OPENRESTY"; else
  fail "binário não encontrado: $OPENRESTY"
  exit 1
fi
if [[ -f $OR_LIB/resty/core.lua ]]; then ok "resty.core em $OR_LIB"; else
  fail "resty/core.lua não está em $OR_LIB"
  exit 1
fi
export LAPIS_OPENRESTY="$OPENRESTY"

say "2. Caminhos LuaJIT (Lux)"
eval "$(lx --lua-version jit path 2>/dev/null | grep -E '^export LUA_(C)?PATH=')"
if [[ -n ${LUA_PATH:-} && -n ${LUA_CPATH:-} ]]; then ok "LUA_PATH e LUA_CPATH obtidos"; else
  fail "lx path não exportou os caminhos"
  exit 1
fi
if "${LUAJIT_BIN:-/usr/bin/luajit}" -e 'assert(require("lsqlite3"))' >/dev/null 2>&1; then ok "lsqlite3 carregável"; else
  fail "lsqlite3 não carrega; rode: lx --lua-version jit sync"
  exit 1
fi

say "3. Parando servidor anterior, se existir"
if [[ -f logs/nginx.pid ]] && kill -0 "$(cat logs/nginx.pid)" 2>/dev/null; then
  kill "$(cat logs/nginx.pid)"
  sleep 1
  ok "servidor anterior parado"
else
  ok "nenhum servidor anterior"
fi

say "4. Gerando nginx.conf"
mkdir -p logs static static/covers/cache logs/client_body_temp
cat >nginx.conf <<EOF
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

  lua_package_path './?.lua;./?/init.lua;$OR_LIB/?.lua;$OR_LIB/?/init.lua;$LUA_PATH';
  lua_package_cpath '$OR_LIB/?.so;$LUA_CPATH';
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
EOF
ok "nginx.conf gerado (porta $PORT)"

say "5. Subindo servidor"
rm -f logs/access.log
LUAJIT_BIN="${LUAJIT_BIN:-/usr/bin/luajit}"
if [[ ! -x $LUAJIT_BIN ]]; then
  fail "LuaJIT não encontrado: $LUAJIT_BIN"
  exit 1
fi
"$LUAJIT_BIN" "$PROJECT/.lux/jit/bin/unwrapped/lapis" server >/tmp/tsukimi_server.log 2>&1 &

say "6. Teste HTTP"
up=0
for _ in $(seq 1 15); do
  if curl -fsS "http://localhost:$PORT/" >/dev/null 2>&1; then
    up=1
    break
  fi
  sleep 1
done
if ((up)); then
  ok "/ -> $(curl -fsS "http://localhost:$PORT/")"
  ok "/health -> $(curl -fsS "http://localhost:$PORT/health")"
else
  fail "servidor não respondeu em 15s"
  echo "  caminhos de /var/log no compilado (se ainda houver, é daí o erro):"
  grep -n '/var/log' nginx.conf.compiled 2>/dev/null | sed 's/^/    /'
  echo "  últimas linhas do log do lapis:"
  tail -n 15 /tmp/tsukimi_server.log | sed 's/^/    /'
  echo "  error.log do projeto:"
  tail -n 10 logs/error.log 2>/dev/null | sed 's/^/    /'
fi

say "7. Banco SQLite"
if [[ -f $TSUKIMI_DB_PATH ]]; then ok "banco em $TSUKIMI_DB_PATH"; else
  warn "banco ainda não existe em $TSUKIMI_DB_PATH; rode ./db_migrate.sh"
fi

echo
if ((fails == 0 && up == 1)); then
  echo "Servidor no ar em http://localhost:$PORT"
else
  echo "Falhou. Manda a saída inteira."
  exit 1
fi
