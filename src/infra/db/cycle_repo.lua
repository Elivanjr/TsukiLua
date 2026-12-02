-- Persistência de ciclos de consumo. Só SQL.
local db = require("src.infra.db.sqlite")

local M = {}

function M.transaction(fn)
  db.transaction(fn)
end

function M.list(media_id)
  return db.query("SELECT id, cycle_number, status, progress_value, started_at, finished_at FROM consumption_cycle WHERE media_id = ? ORDER BY cycle_number", media_id)
end

function M.active_rows(media_id)
  return db.query("SELECT id FROM consumption_cycle WHERE media_id = ? AND status IN ('IN_PROGRESS','ON_HOLD')", media_id)
end

function M.next_number(media_id)
  local row = db.query("SELECT COALESCE(MAX(cycle_number), 0) + 1 AS number FROM consumption_cycle WHERE media_id = ?", media_id)
  return row[1].number
end

function M.insert(media_id, number, status, progress)
  db.query("INSERT INTO consumption_cycle (media_id, cycle_number, status, progress_value, started_at) VALUES (?, ?, ?, ?, CURRENT_DATE)", media_id, number, status, progress)
end

function M.set_library_status(media_id, status)
  db.query("UPDATE media SET library_status = ? WHERE id = ?", status, media_id)
end

function M.update(id, status, progress)
  db.query("UPDATE consumption_cycle SET status = ?, progress_value = ?, finished_at = CASE WHEN ? IN ('COMPLETED','DROPPED') THEN CURRENT_DATE ELSE NULL END WHERE id = ?", status, progress, status, id)
end

return M
