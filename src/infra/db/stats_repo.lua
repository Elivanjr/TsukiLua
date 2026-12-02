-- Consultas agregadas para o dashboard e as estatísticas. Só SQL.
local db = require("src.infra.db.sqlite")

local M = {}

function M.totals()
  return db.query("SELECT COUNT(*) total, COALESCE(SUM(total_units),0) units FROM media WHERE archived_at IS NULL")
end

function M.status_counts()
  return db.query("SELECT library_status status, COUNT(*) total FROM media WHERE archived_at IS NULL GROUP BY library_status ORDER BY library_status")
end

function M.by_type()
  return db.query("SELECT media_type, COUNT(*) total FROM media WHERE archived_at IS NULL GROUP BY media_type ORDER BY total DESC")
end

function M.by_genre(limit)
  return db.query("SELECT g.genre_name genre, COUNT(*) total FROM media_genre g JOIN media m ON m.id = g.media_id WHERE m.archived_at IS NULL GROUP BY g.genre_name ORDER BY total DESC, genre LIMIT ?", limit)
end

function M.by_score()
  return db.query("SELECT score, COUNT(*) total FROM media WHERE archived_at IS NULL AND score IS NOT NULL GROUP BY score ORDER BY score")
end

function M.completed_by_year()
  return db.query("SELECT strftime('%Y', COALESCE(first_completed_at, archived_at)) year, COUNT(*) total FROM media WHERE archived_at IS NULL AND COALESCE(first_completed_at, archived_at) IS NOT NULL GROUP BY year ORDER BY year")
end

function M.cycle_status_counts()
  return db.query("SELECT status, COUNT(*) total FROM consumption_cycle GROUP BY status")
end

function M.cycle_total()
  return db.query("SELECT COUNT(*) total FROM consumption_cycle")
end

return M
