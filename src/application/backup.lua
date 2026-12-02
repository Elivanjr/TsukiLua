-- Caso de uso: exportar e importar o backup JSON.
local cjson = require("cjson.safe")
local repo = require("src.infra.db.backup_repo")

local M = {}

function M.export()
  return repo.read_all()
end

-- Devolve true, ou nil e a mensagem de erro para o usuário.
function M.import(json_text)
  local payload = cjson.decode(json_text or "")
  if not payload or type(payload.media) ~= "table" then return nil, "Backup JSON inválido." end
  local ok, err = pcall(repo.transaction, function() repo.write_all(payload) end)
  if not ok then return nil, tostring(err) end
  return true
end

return M
