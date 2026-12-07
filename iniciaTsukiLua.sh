#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

if [[ -f "$ROOT/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$ROOT/.env"
  set +a
fi

PORT="${TSUKILUA_PORT:-8080}"
BIND="${TSUKILUA_BIND:-127.0.0.1}"
export TSUKILUA_DB_PATH="${TSUKILUA_DB_PATH:-$ROOT/data/tsukilua.db}"
PID_FILE="$ROOT/logs/tsukilua.pid"
LOG_FILE="$ROOT/logs/tsukilua.log"

die() {
  echo "[FALHA] $1" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || die "$1 não encontrado"
}

setup() {
  require_command luarocks
  require_command luajit
  require_command gcc

  local include_dir="${LUA_INCDIR:-}"
  if [[ -z "$include_dir" ]]; then
    for candidate in /usr/include/luajit-2.1 /usr/local/include/luajit-2.1; do
      if [[ -f "$candidate/lua.h" ]]; then
        include_dir="$candidate"
        break
      fi
    done
  fi
  [[ -n "$include_dir" ]] || die 'headers do LuaJIT não encontrados'

  LUA_INCDIR="$include_dir" luarocks --lua-version=5.1 --tree=lua_modules \
    install --only-deps tsukilua-0.1.0-1.rockspec
  LUA_INCDIR="$include_dir" luarocks --lua-version=5.1 --tree=lua_modules \
    install busted

  if ! luajit -e 'assert(require("turbo"))' >/dev/null 2>&1; then
    die 'Turbo ausente; execute ./scripts/install-turbo.sh uma vez'
  fi
}

migrate() {
  require_command sqlite3
  mkdir -p "$(dirname "$TSUKILUA_DB_PATH")"

  local migration version applied
  for migration in database/migrations/*.sql; do
    version="$(basename "$migration" .sql)"
    applied="$(sqlite3 "$TSUKILUA_DB_PATH" \
      "SELECT count(*) FROM schema_migrations WHERE version='$version';" \
      2>/dev/null || true)"

    if [[ "$applied" != 1 ]]; then
      echo "Aplicando $version"
      {
        echo 'BEGIN;'
        cat "$migration"
        echo 'COMMIT;'
      } | sqlite3 -bail "$TSUKILUA_DB_PATH"
    fi
  done
}

load_project_dependencies() {
  if [[ -d lua_modules ]] && command -v luarocks >/dev/null 2>&1; then
    eval "$(luarocks --lua-version=5.1 --tree=lua_modules path 2>/dev/null)" || true
  fi
}

check_dependencies() {
  require_command luajit
  load_project_dependencies
  "$LUAJIT_BIN" -e 'assert(require("turbo")); assert(require("lsqlite3")); assert(require("etlua")); assert(require("cjson.safe")); assert(require("socket"))' \
    >/dev/null 2>&1 || die 'dependências ausentes; execute ./iniciaTsukiLua.sh --setup'
}

stop_previous_server() {
  if [[ -f "$PID_FILE" ]] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
    echo 'Parando instância anterior'
    kill "$(cat "$PID_FILE")"
    sleep 1
  fi
}

start_server() {
  mkdir -p logs
  stop_previous_server
  TSUKILUA_PORT="$PORT" TSUKILUA_BIND="$BIND" \
    nohup "$LUAJIT_BIN" main.lua >"$LOG_FILE" 2>&1 &
  echo $! >"$PID_FILE"
}

wait_for_server() {
  local attempt
  for attempt in $(seq 1 15); do
    if curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
      echo "TsukiLua no ar em http://localhost:$PORT"
      return 0
    fi
    sleep 1
  done
  die "servidor não respondeu; veja $LOG_FILE"
}

main() {
  case "${1:-}" in
    --setup)
      setup
      echo 'Ambiente pronto.'
      ;;
    --migrate)
      migrate
      ;;
    '')
      LUAJIT_BIN="${LUAJIT_BIN:-$(command -v luajit 2>/dev/null || true)}"
      [[ -n "$LUAJIT_BIN" ]] || die 'luajit ausente; execute ./iniciaTsukiLua.sh --setup'
      check_dependencies
      migrate
      start_server
      wait_for_server
      ;;
    *)
      echo "Uso: $0 [--setup|--migrate]" >&2
      exit 1
      ;;
  esac
}

main "$@"
