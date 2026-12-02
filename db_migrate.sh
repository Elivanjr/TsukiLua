#!/usr/bin/env bash
# db_migrate.sh: aplica, em ordem, as migrations de database/migrations que ainda
# não estão em schema_migrations. Banco SQLite em TSUKILUA_DB_PATH
# (padrão: data/tsukilua.db, dentro do projeto). Cada migration roda em uma
# transação: ou aplica inteira, ou não aplica nada.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DB="${TSUKILUA_DB_PATH:-$ROOT/data/tsukilua.db}"
MIG_DIR="$ROOT/database/migrations"

if ! command -v sqlite3 >/dev/null 2>&1; then
  echo "[FALHA] sqlite3 não encontrado no PATH"
  exit 1
fi

mkdir -p "$(dirname "$DB")"

is_applied() {
  local exists n
  exists=$(sqlite3 "$DB" "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='schema_migrations';")
  [[ $exists == 1 ]] || return 1
  n=$(sqlite3 "$DB" "SELECT count(*) FROM schema_migrations WHERE version='$1';")
  [[ $n == 1 ]]
}

shopt -s nullglob
files=("$MIG_DIR"/*.sql)
if ((${#files[@]} == 0)); then
  echo "[FALHA] nenhuma migration em $MIG_DIR"
  exit 1
fi

for file in "${files[@]}"; do
  version=$(basename "$file" .sql)
  if is_applied "$version"; then
    echo "[OK]     já aplicada: $version"
  else
    echo "[APLICA] $version"
    if { echo "BEGIN;"; cat "$file"; echo "COMMIT;"; } | sqlite3 -bail "$DB"; then
      echo "[OK]     $version"
    else
      echo "[FALHA]  $version"
      exit 1
    fi
  fi
done
echo "Banco em dia: $DB"
