-- Caso de uso: ciclos de consumo. Regra: uma obra tem no máximo um ciclo ativo.
local repo = require("src.infra.db.cycle_repo")

local M = {}

local STATUSES = { IN_PROGRESS = true, ON_HOLD = true, DROPPED = true, COMPLETED = true }

function M.list(media_id)
  return repo.list(media_id)
end

function M.start(media_id, status, progress)
  status = status or "IN_PROGRESS"
  if not STATUSES[status] then error("Status de ciclo inválido.") end
  repo.transaction(function()
    local active = repo.active_rows(media_id)
    if active and #active > 0 then error("Esta obra já possui um ciclo ativo.") end
    repo.insert(media_id, repo.next_number(media_id), status, progress or 0)
    repo.set_library_status(media_id, status)
  end)
end

function M.update(id, status, progress)
  repo.update(id, status, progress or 0)
end

return M
