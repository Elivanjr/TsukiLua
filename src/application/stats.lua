-- Caso de uso: agregações do dashboard e da tela de estatísticas.
local repo = require("src.infra.db.stats_repo")

local M = {}

function M.summary()
  local totals = repo.totals()
  return totals[1] or {}, repo.status_counts() or {}
end

function M.by_type()
  return repo.by_type()
end

function M.by_genre(limit)
  return repo.by_genre(tonumber(limit) or 10)
end

function M.by_score()
  return repo.by_score()
end

function M.completed_by_year()
  return repo.completed_by_year()
end

function M.cycles()
  local rows = repo.cycle_status_counts() or {}
  local total = repo.cycle_total()
  return rows, total and total[1] and tonumber(total[1].total) or 0
end

return M
