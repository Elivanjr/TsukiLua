#!/usr/bin/env bash
# Teste de ponta a ponta: sobe o servidor Turbo num banco temporário e percorre
# o fluxo real com curl (cookies, CSRF, formulários, upload multipart, backup).
set -uo pipefail
cd "$(dirname "$0")/.."
PORT="${E2E_PORT:-18181}"
if [[ -d lua_modules ]]; then
  eval "$(luarocks --lua-version=5.1 --tree=lua_modules path 2>/dev/null)" || true
fi
DB="/tmp/tsukilua_e2e_test.db"
JAR="$(mktemp)"
LOG="$(mktemp)"
rm -f "$DB"
TSUKILUA_DB_PATH="$DB" ./iniciaTsukiLua.sh --migrate >/dev/null || { echo "FALHA: migrations"; exit 1; }
TSUKILUA_DB_PATH="$DB" TSUKILUA_PORT="$PORT" luajit main.lua >"$LOG" 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null; rm -f "$JAR" "$DB"' EXIT

B="http://127.0.0.1:$PORT"
for _ in $(seq 1 20); do
  curl -fs "$B/health" >/dev/null 2>&1 && break
  if ! kill -0 "$PID" 2>/dev/null; then
    echo "FALHA: o servidor não subiu. Saída do processo:"
    sed 's/^/  /' "$LOG"
    echo "Dica: rode ./iniciaTsukiLua.sh --setup (dependências) e confira o Turbo (sudo luarocks --lua-version=5.1 install turbo)."
    exit 1
  fi
  sleep 0.3
done

pass=0; failed=0
check() { # nome, esperado, obtido
  if [[ "$2" == "$3" ]]; then pass=$((pass+1)); echo "  ok   $1"
  else failed=$((failed+1)); echo "  FALHA $1: esperado [$2] obtido [$3]"; fi
}
contains() { # nome, trecho, texto
  if grep -qF -- "$2" <<<"$3"; then pass=$((pass+1)); echo "  ok   $1"
  else failed=$((failed+1)); echo "  FALHA $1: não achei [$2]"; fi
}

token() { grep -o 'name="csrf_token" value="[^"]*"' | head -1 | sed 's/.*value="\([^"]*\)"/\1/'; }

echo "== páginas"
check "/health"        200 "$(curl -s -o /dev/null -w '%{http_code}' $B/health)"
check "raiz redireciona" 302 "$(curl -s -o /dev/null -w '%{http_code}' $B/)"
check "/library 200"   200 "$(curl -s -o /dev/null -w '%{http_code}' $B/library)"
check "obra inexistente 404" 404 "$(curl -s -o /dev/null -w '%{http_code}' $B/library/999)"
check "css estático"   200 "$(curl -s -o /dev/null -w '%{http_code}' $B/static/css/app.css)"

echo "== formulário e CSRF"
FORM=$(curl -s -c "$JAR" -b "$JAR" $B/library/new)
TOK=$(token <<<"$FORM")
check "formulário traz token" 1 "$([[ -n $TOK ]] && echo 1 || echo 0)"
check "cookie de sessão emitido" 1 "$(grep -c tsukilua_token "$JAR")"

check "POST sem token é 403" 403 "$(curl -s -o /dev/null -w '%{http_code}' -b "$JAR" -d 'title=Sem+token&media_type=ANIME&progress_unit=EPISODE' $B/library)"
check "POST com token inválido é 403" 403 "$(curl -s -o /dev/null -w '%{http_code}' -b "$JAR" -d 'csrf_token=errado&title=X&media_type=ANIME&progress_unit=EPISODE' $B/library)"

echo "== criar e exibir obra"
RES=$(curl -s -o /dev/null -w '%{http_code} %{redirect_url}' -b "$JAR" \
  --data-urlencode "csrf_token=$TOK" --data-urlencode "title=Tom & Jerry" \
  -d 'media_type=ANIME&progress_unit=EPISODE&library_status=PLANNED&priority=NORMAL&score=8&tags_text=classico' $B/library)
check "criar redireciona" 302 "${RES%% *}"
ID=$(sed 's#.*/library/##' <<<"${RES#* }")
check "id criado" 1 "$([[ $ID =~ ^[0-9]+$ ]] && echo 1 || echo 0)"
PAGE=$(curl -s -b "$JAR" $B/library/$ID)
contains "título com & escapado uma vez (D5)" "Tom &amp; Jerry" "$PAGE"
check "sem escape duplo (D5)" 0 "$(grep -c '&amp;amp;' <<<"$PAGE")"
contains "tag aparece na página" "classico" "$PAGE"

echo "== editar, arquivar e ciclo"
FORM=$(curl -s -b "$JAR" $B/library/$ID/edit)
TOK=$(token <<<"$FORM")
check "edição redireciona" 302 "$(curl -s -o /dev/null -w '%{http_code}' -b "$JAR" --data-urlencode "csrf_token=$TOK" --data-urlencode "title=Editada" -d 'media_type=ANIME&progress_unit=EPISODE&library_status=PLANNED&priority=NORMAL' $B/library/$ID/update)"
contains "edição persistida" "Editada" "$(curl -s -b "$JAR" $B/library/$ID)"
check "ciclo redireciona" 302 "$(curl -s -o /dev/null -w '%{http_code}' -b "$JAR" --data-urlencode "csrf_token=$TOK" -d 'cycle_status=IN_PROGRESS&progress_value=2' $B/library/$ID/cycles)"
check "arquivar redireciona" 302 "$(curl -s -o /dev/null -w '%{http_code}' -b "$JAR" --data-urlencode "csrf_token=$TOK" -d 'action=archive' $B/library/$ID/archive)"
check "obra arquivada some" 404 "$(curl -s -o /dev/null -w '%{http_code}' -b "$JAR" $B/library/$ID)"

echo "== importação XML (multipart)"
XML=$(mktemp --suffix=.xml)
cat >"$XML" <<'XMLEOF'
<?xml version="1.0"?><myanimelist>
<anime><series_animedb_id>77</series_animedb_id><series_title>Importada</series_title><series_episodes>0</series_episodes><my_status>Completed</my_status><my_watched_episodes>12</my_watched_episodes><my_score>0</my_score><my_start_date>2020-01-02</my_start_date><my_finish_date>2020-02-03</my_finish_date></anime>
</myanimelist>
XMLEOF
FORM=$(curl -s -b "$JAR" $B/import/mal/xml)
TOK=$(token <<<"$FORM")
RESP=$(curl -s -b "$JAR" -F "csrf_token=$TOK" -F "anime_xml=@$XML" $B/import/mal/xml)
contains "XML importado" "Importação concluída" "$RESP"
contains "contagem de importados" "1" "$RESP"
LIB=$(curl -s -b "$JAR" $B/library)
contains "obra importada aparece" "Importada" "$LIB"
rm -f "$XML"

echo "== backup"
BK=$(curl -s -b "$JAR" $B/backup/export)
contains "export tem media" '"media"' "$BK"
contains "export tem tag" '"tag"' "$BK"

echo "== log do servidor"
check "sem erro 500 no log" 0 "$(grep -c ' 500 ' "$LOG")"

echo
echo "resultado: $pass ok, $failed falha(s)"
[[ $failed -eq 0 ]]
