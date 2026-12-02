-- SQL usado pelas importações de MAL.
local db = require("src.infra.db.sqlite")

local M = {}

function M.transaction(fn)
  db.transaction(fn)
end

function M.find_by_mal_id(mal_id)
  local rows = db.query("SELECT media_id FROM external_identifier WHERE source = 'MAL' AND external_id = ? LIMIT 1", tostring(mal_id))
  return rows and rows[1] or nil
end

function M.add_cycle(media_id, status, progress, started_at, finished_at)
  db.query("INSERT INTO consumption_cycle (media_id, cycle_number, status, progress_value, started_at, finished_at) VALUES (?, 1, ?, ?, ?, ?)",
    media_id, status, progress, started_at, finished_at)
end

function M.set_first_completed(media_id, finished_at)
  db.query("UPDATE media SET first_completed_at = ? WHERE id = ?", finished_at, media_id)
end

return M
