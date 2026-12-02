-- SQL do backup JSON. Ordem de tabelas e colunas é parte do formato do arquivo.
local db = require("src.infra.db.sqlite")

local M = {}

function M.transaction(fn)
  db.transaction(fn)
end

M.TABLES = { "media", "consumption_cycle", "external_identifier", "media_genre", "tag", "media_tag" }

function M.read_all()
  local result = {}
  for _, table_name in ipairs(M.TABLES) do
    result[table_name] = db.query("SELECT * FROM " .. table_name)
  end
  return result
end

-- Grava o conteúdo de um backup. Deve rodar dentro de db.transaction.
function M.write_all(payload)
  for _, item in ipairs(payload.media or {}) do
    db.query("INSERT INTO media (id,title,original_title,synopsis,release_year,media_type,subtype,progress_unit,total_units,library_status,priority,score,comments_markdown,cover_path,first_completed_at,archived_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET title=excluded.title, original_title=excluded.original_title, synopsis=excluded.synopsis, cover_path=excluded.cover_path, archived_at=excluded.archived_at",
      item.id, item.title, item.original_title, item.synopsis, item.release_year, item.media_type, item.subtype, item.progress_unit, item.total_units, item.library_status, item.priority, item.score, item.comments_markdown, item.cover_path, item.first_completed_at, item.archived_at)
  end
  for _, item in ipairs(payload.tag or {}) do
    db.query("INSERT OR IGNORE INTO tag (id, name) VALUES (?, ?)", item.id, item.name)
  end
  for _, item in ipairs(payload.consumption_cycle or {}) do
    db.query("INSERT OR IGNORE INTO consumption_cycle (id, media_id, cycle_number, status, progress_value, started_at, finished_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
      item.id, item.media_id, item.cycle_number, item.status, item.progress_value, item.started_at, item.finished_at)
  end
  for _, item in ipairs(payload.external_identifier or {}) do
    db.query("INSERT OR IGNORE INTO external_identifier (id, media_id, source, external_id) VALUES (?, ?, ?, ?)",
      item.id, item.media_id, item.source, item.external_id)
  end
  for _, item in ipairs(payload.media_genre or {}) do
    db.query("INSERT OR IGNORE INTO media_genre (id, media_id, genre_name, source) VALUES (?, ?, ?, ?)",
      item.id, item.media_id, item.genre_name, item.source)
  end
  for _, item in ipairs(payload.media_tag or {}) do
    db.query("INSERT OR IGNORE INTO media_tag (media_id, tag_id) VALUES (?, ?)", item.media_id, item.tag_id)
  end
end

return M
