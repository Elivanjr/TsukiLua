-- database/sqlite.lua
-- Driver SQLite (lsqlite3) com a mesma interface que o código usava do lapis.db:
--   db.query(sql, ...)  -> "?" como placeholder; SELECT devolve lista de linhas;
--                          escrita devolve { insert_id = ..., affected_rows = ... }
--   db.NULL             -> NULL explícito em um parâmetro
--
-- Conexão: uma por requisição (ngx.ctx), para que BEGIN/COMMIT feitos em várias
-- chamadas usem a mesma conexão. Sem ngx (testes, CLI), fica em cache do módulo.

local sqlite3 = require("lsqlite3")

local M = {}

M.NULL = setmetatable({}, { __tostring = function() return "NULL" end })

local ngx_null = ngx and ngx.null
local module_conn

local function db_path()
  return os.getenv("TSUKIMI_DB_PATH") or "data/tsukimi.db"
end

local function connect()
  local ctx = ngx and ngx.ctx
  local existing = ctx and ctx.tsukimi_db or module_conn
  if existing then return existing end

  local path = db_path()
  local db, err = sqlite3.open(path)
  assert(db, "Não consegui abrir o banco SQLite em " .. path .. ": " .. tostring(err))
  db:busy_timeout(5000)
  assert(db:exec("PRAGMA foreign_keys = ON;") == sqlite3.OK, db:errmsg())

  if ctx then ctx.tsukimi_db = db else module_conn = db end
  return db
end

local function is_null(value)
  return value == nil or value == M.NULL or (ngx_null ~= nil and value == ngx_null)
end

local function bind_all(stmt, args, count)
  for i = 1, count do
    local value = args[i]
    if is_null(value) then
      if stmt.bind_null then
        stmt:bind_null(i)
      else
        stmt:bind(i, nil)
      end
    elseif type(value) == "boolean" then
      local integer = value and 1 or 0
      if stmt.bind_int then
        stmt:bind_int(i, integer)
      else
        stmt:bind(i, integer)
      end
    elseif type(value) == "number" and value == math.floor(value) then
      if stmt.bind_int then
        stmt:bind_int(i, value)
      else
        stmt:bind(i, value)
      end
    else
      stmt:bind(i, value)
    end
  end
end

function M.query(sql, ...)
  local db = connect()
  local count = select("#", ...)
  local args = { ... }

  local stmt = db:prepare(sql)
  if not stmt then error(db:errmsg() .. " — SQL: " .. sql, 2) end

  local ok, result = pcall(function()
    bind_all(stmt, args, count)
    local is_select = sql:lower():match("^%s*select") or sql:lower():match("^%s*with")
    if is_select then
      local rows = {}
      local step = stmt:step()
      while step == sqlite3.ROW do
        local row = stmt:get_named_values()
        -- Algumas builds do lsqlite3 expõem SQL NULL como uma tabela-sentinela.
        -- A aplicação espera o mesmo contrato do backend anterior: NULL como nil.
        for key, value in pairs(row) do
          if type(value) == "table" or (ngx_null ~= nil and value == ngx_null) then
            row[key] = nil
          end
        end
        rows[#rows + 1] = row
        step = stmt:step()
      end
      if step ~= sqlite3.DONE then error(db:errmsg() .. " — SQL: " .. sql, 0) end
      return rows
    end

    local step = stmt:step()
    if step ~= sqlite3.DONE and step ~= sqlite3.ROW then
      error(db:errmsg() .. " — SQL: " .. sql, 0)
    end
    return { insert_id = db:last_insert_rowid(), affected_rows = db:changes() }
  end)

  stmt:finalize()
  if not ok then error(result, 2) end
  return result
end

-- Executa fn dentro de BEGIN IMMEDIATE. COMMIT faz parte do bloco protegido:
-- se falhar, ROLLBACK e o erro é repassado.
function M.transaction(fn)
  M.query("BEGIN IMMEDIATE")
  local ok, err = pcall(function()
    fn()
    M.query("COMMIT")
  end)
  if not ok then
    pcall(function() M.query("ROLLBACK") end)
    error(err, 0)
  end
end

return M
