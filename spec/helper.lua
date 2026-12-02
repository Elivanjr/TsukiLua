-- Helper de caracterização (T0). Não altera código de produção.
-- O driver lê TSUKIMI_DB_PATH do ambiente; a suíte deve rodar com:
--   TSUKIMI_DB_PATH=/tmp/tsukimi_test.db luajit $(which busted) --lua=luajit
package.path = "./?.lua;./?/init.lua;" .. package.path

local path = os.getenv("TSUKIMI_DB_PATH")
assert(path and path:find("test"), "defina TSUKIMI_DB_PATH com um caminho de teste")

require("lapis.config")("development", {
  secret = string.rep("s", 64),
  session_name = "tsukimi_test",
})

local sqlite3 = require("lsqlite3")
local H = {}

local TABLES = { "media_tag", "media_genre", "external_identifier", "consumption_cycle", "media", "tag" }

-- Cria o schema uma única vez por execução (equivale ao db_migrate.sh).
if not H.initialized then
  os.remove(path)
  local conn = assert(sqlite3.open(path))
  for _, file in ipairs({ "database/migrations/001_initial_schema.sql", "database/migrations/002_remove_invalid_table_values.sql" }) do
    local f = assert(io.open(file, "r"))
    local sql = f:read("*a")
    f:close()
    assert(conn:exec(sql) == sqlite3.OK, conn:errmsg())
  end
  conn:close()
  H.initialized = true
end

-- Esvazia o banco entre testes.
function H.reset()
  local db = require("src.infra.db.sqlite")
  for _, t in ipairs(TABLES) do db.query("DELETE FROM " .. t) end
  db.query("DELETE FROM sqlite_sequence")
end

-- Requisição fake com token CSRF válido (mesmo mecanismo do lapis.csrf).
function H.request(params)
  local csrf = require("lapis.csrf")
  local req = { cookies = {}, params = params or {} }
  req.params.csrf_token = csrf.generate_token(req)
  return req
end

-- Requisição sem token, para checar rejeição.
function H.bare_request(params)
  return { cookies = {}, params = params or {} }
end

return H
