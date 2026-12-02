local db = require("database.sqlite")

local Cycle = {}

local STATUSES = { IN_PROGRESS = true, ON_HOLD = true, DROPPED = true, COMPLETED = true }

function Cycle.list(media_id)
  return db.query("SELECT id, cycle_number, status, progress_value, started_at, finished_at FROM consumption_cycle WHERE media_id = ? ORDER BY cycle_number", media_id)
end

function Cycle.start(media_id, status, progress)
  status = status or "IN_PROGRESS"
  if not STATUSES[status] then error("Status de ciclo inválido.") end
  db.query("BEGIN IMMEDIATE")
  local ok, err = pcall(function()
    local active = db.query("SELECT id FROM consumption_cycle WHERE media_id = ? AND status IN ('IN_PROGRESS','ON_HOLD')", media_id)
    if active and #active > 0 then error("Esta obra já possui um ciclo ativo.") end
    local row = db.query("SELECT COALESCE(MAX(cycle_number), 0) + 1 AS number FROM consumption_cycle WHERE media_id = ?", media_id)
    db.query("INSERT INTO consumption_cycle (media_id, cycle_number, status, progress_value, started_at) VALUES (?, ?, ?, ?, CURRENT_DATE)", media_id, row[1].number, status, progress or 0)
    db.query("UPDATE media SET library_status = ? WHERE id = ?", status, media_id)
    db.query("COMMIT")
  end)
  if not ok then pcall(function() db.query("ROLLBACK") end); error(err) end
end

function Cycle.update(id, status, progress)
  db.query("UPDATE consumption_cycle SET status = ?, progress_value = ?, finished_at = CASE WHEN ? IN ('COMPLETED','DROPPED') THEN CURRENT_DATE ELSE NULL END WHERE id = ?", status, progress or 0, status, id)
end

return Cycle
