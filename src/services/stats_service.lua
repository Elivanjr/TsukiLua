local db = require("database.sqlite")
local Service = {}

function Service.summary()
  local totals = db.query("SELECT COUNT(*) total, COALESCE(SUM(total_units),0) units FROM media WHERE archived_at IS NULL")
  local statuses = db.query("SELECT library_status status, COUNT(*) total FROM media WHERE archived_at IS NULL GROUP BY library_status ORDER BY library_status")
  return totals[1] or {}, statuses or {}
end

function Service.by_type()
  return db.query("SELECT media_type, COUNT(*) total FROM media WHERE archived_at IS NULL GROUP BY media_type ORDER BY total DESC")
end

function Service.by_genre(limit)
  limit = tonumber(limit) or 10
  return db.query("SELECT g.genre_name genre, COUNT(*) total FROM media_genre g JOIN media m ON m.id = g.media_id WHERE m.archived_at IS NULL GROUP BY g.genre_name ORDER BY total DESC, genre LIMIT ?", limit)
end

function Service.by_score()
  return db.query("SELECT score, COUNT(*) total FROM media WHERE archived_at IS NULL AND score IS NOT NULL GROUP BY score ORDER BY score")
end

function Service.completed_by_year()
  return db.query("SELECT strftime('%Y', COALESCE(first_completed_at, archived_at)) year, COUNT(*) total FROM media WHERE archived_at IS NULL AND COALESCE(first_completed_at, archived_at) IS NOT NULL GROUP BY year ORDER BY year")
end

function Service.cycles()
  local rows = db.query("SELECT status, COUNT(*) total FROM consumption_cycle GROUP BY status")
  local total = db.query("SELECT COUNT(*) total FROM consumption_cycle")
  return rows or {}, total and total[1] and tonumber(total[1].total) or 0
end

return Service
