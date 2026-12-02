local db = require("database.sqlite")
local Media = require("src.models.media")

local Service = {}

local columns = [[id, title, original_title, synopsis, release_year, media_type,
  subtype, progress_unit, total_units, library_status, priority, score,
  comments_markdown, organizations_text, people_text, cover_path,
  first_completed_at, archived_at,
  (SELECT external_id FROM external_identifier
    WHERE media_id = media.id AND source = 'MAL' LIMIT 1) AS external_mal,
  (SELECT external_id FROM external_identifier
    WHERE media_id = media.id AND source = 'ANILIST' LIMIT 1) AS external_anilist]]

local function normalize(rows)
  local null_value = ngx and ngx.null
  for _, row in ipairs(rows or {}) do
    for key, value in pairs(row) do
      -- lsqlite3 pode representar SQL NULL pelo sentinela ngx.null ou por
      -- uma tabela-sentinela própria, dependendo da versão carregada.
      if (null_value and value == null_value) or type(value) == "table" then
        row[key] = nil
      end
    end
  end
  return rows
end

local function split_values(value)
  if value ~= nil and type(value) ~= "string" then error("metadata deve ser texto, recebido " .. type(value)) end
  local result = {}
  for item in (value or ""):gmatch("[^,;\n]+") do
    item = item:gsub("^%s+", ""):gsub("%s+$", "")
    if item ~= "" then result[#result + 1] = item end
  end
  return result
end

local function sync_metadata(id, values)
  db.query("DELETE FROM external_identifier WHERE media_id = ?", id)
  if values.external_mal then db.query("INSERT INTO external_identifier (media_id, source, external_id) VALUES (?, 'MAL', ?)", id, values.external_mal) end
  if values.external_anilist then db.query("INSERT INTO external_identifier (media_id, source, external_id) VALUES (?, 'ANILIST', ?)", id, values.external_anilist) end
  db.query("DELETE FROM media_genre WHERE media_id = ?", id)
  for _, genre in ipairs(split_values(values.genres_text)) do db.query("INSERT OR IGNORE INTO media_genre (media_id, genre_name, source) VALUES (?, ?, 'MANUAL')", id, genre) end
  local old = db.query("SELECT tag_id FROM media_tag WHERE media_id = ?", id)
  db.query("DELETE FROM media_tag WHERE media_id = ?", id)
  for _, name in ipairs(split_values(values.tags_text)) do
    db.query("INSERT INTO tag (name) VALUES (?) ON CONFLICT(name) DO NOTHING", name)
    local row = db.query("SELECT id FROM tag WHERE name = ?", name)
    if row and row[1] then db.query("INSERT OR IGNORE INTO media_tag (media_id, tag_id) VALUES (?, ?)", id, row[1].id) end
  end
  for _, row in ipairs(old or {}) do db.query("DELETE FROM tag WHERE id = ? AND NOT EXISTS (SELECT 1 FROM media_tag WHERE tag_id = ?)", row.tag_id, row.tag_id) end
end

function Service.metadata(id)
  local identifiers = db.query("SELECT source, external_id FROM external_identifier WHERE media_id = ?", id)
  local genres = db.query("SELECT genre_name FROM media_genre WHERE media_id = ? ORDER BY genre_name", id)
  local tags = db.query("SELECT t.name FROM tag t JOIN media_tag mt ON mt.tag_id=t.id WHERE mt.media_id = ? ORDER BY t.name", id)
  local result = { tags = {}, genres = {}, external_mal = nil, external_anilist = nil }
  for _, row in ipairs(identifiers or {}) do result["external_" .. row.source:lower()] = row.external_id end
  for _, row in ipairs(genres or {}) do result.genres[#result.genres + 1] = row.genre_name end
  for _, row in ipairs(tags or {}) do result.tags[#result.tags + 1] = row.name end
  return result
end

function Service.list(filters)
  filters = filters or {}
  local page = type(filters.page) == "string" and tonumber(filters.page) or 1
  if page < 1 then page = 1 end
  page = math.floor(page)
  local page_size = 24
  local clauses, params = { "archived_at IS NULL" }, {}
  if filters.q and filters.q ~= "" then
    clauses[#clauses + 1] = "(title LIKE ? OR original_title LIKE ?)"
    local term = "%" .. filters.q .. "%"
    params[#params + 1] = term
    params[#params + 1] = term
  end
  if Media.types[filters.media_type] then
    clauses[#clauses + 1] = "media_type = ?"
    params[#params + 1] = filters.media_type
  end
  if Media.statuses[filters.library_status] then
    clauses[#clauses + 1] = "library_status = ?"
    params[#params + 1] = filters.library_status
  end
  local ordering = {
    recent = "id DESC", title = "title ASC, id DESC", score = "score DESC, title ASC",
  }
  local order = ordering[filters.order] or ordering.recent
  local where = table.concat(clauses, " AND ")
  local count = db.query("SELECT COUNT(*) AS total FROM media WHERE " .. where, unpack(params))
  local total = tonumber(count[1].total) or 0
  page = math.min(page, math.max(1, math.ceil(total / page_size)))
  local query = "SELECT " .. columns .. " FROM media WHERE " .. where
    .. " ORDER BY " .. order .. " LIMIT ? OFFSET ?"
  local page_params = {}
  for _, value in ipairs(params) do page_params[#page_params + 1] = value end
  page_params[#page_params + 1] = page_size
  page_params[#page_params + 1] = (page - 1) * page_size
  return normalize(db.query(query, unpack(page_params))), total, page, page_size
end

function Service.find(id)
  local rows = db.query("SELECT " .. columns .. " FROM media WHERE id = ? AND archived_at IS NULL LIMIT 1", id)
  normalize(rows)
  if not rows or not rows[1] then return nil end
  local item = rows[1]
  for _, key in ipairs({
    "original_title", "synopsis", "subtype", "release_year", "total_units",
    "score", "comments_markdown", "organizations_text", "people_text",
    "cover_path", "first_completed_at", "archived_at",
  }) do
    if item[key] == nil then item[key] = "" end
  end
  local metadata = Service.metadata(id)
  item.external_mal, item.external_anilist = metadata.external_mal, metadata.external_anilist
  item.tags_text, item.genres_text = table.concat(metadata.tags, ", "), table.concat(metadata.genres, ", ")
  return item
end

function Service.find_any(id)
  local rows = db.query("SELECT " .. columns .. " FROM media WHERE id = ? LIMIT 1", id)
  normalize(rows)
  if not rows or not rows[1] then return nil end
  return rows[1]
end

function Service.create(values)
  local result = db.query([[INSERT INTO media
    (title, original_title, synopsis, release_year, media_type, subtype,
     progress_unit, total_units, library_status, priority, score, comments_markdown, cover_path)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]],
    values.title, values.original_title or db.NULL, values.synopsis or db.NULL,
    values.release_year or db.NULL, values.media_type, values.subtype or db.NULL,
    values.progress_unit, values.total_units or db.NULL, values.library_status,
    values.priority, values.score or db.NULL, values.comments_markdown or db.NULL, values.cover_path or db.NULL)
  local id = assert(result and result.insert_id, "SQLite não retornou o identificador da obra.")
  sync_metadata(id, values)
  return id
end

function Service.update(id, values)
  db.query([[UPDATE media SET title = ?, original_title = ?, synopsis = ?,
    release_year = ?, media_type = ?, subtype = ?, progress_unit = ?,
    total_units = ?, library_status = ?, priority = ?, score = ?, comments_markdown = ?, cover_path = ?
    WHERE id = ? AND archived_at IS NULL]],
    values.title, values.original_title or db.NULL, values.synopsis or db.NULL,
    values.release_year or db.NULL, values.media_type, values.subtype or db.NULL,
    values.progress_unit, values.total_units or db.NULL, values.library_status,
    values.priority, values.score or db.NULL, values.comments_markdown or db.NULL, values.cover_path or db.NULL, id)
  sync_metadata(id, values)
end

function Service.archive(id, archived)
  db.query("UPDATE media SET archived_at = " .. (archived and "CURRENT_TIMESTAMP" or "NULL") .. " WHERE id = ?", id)
end

function Service.recent(limit)
  limit = tonumber(limit) or 4
  return normalize(db.query("SELECT " .. columns .. " FROM media WHERE archived_at IS NULL ORDER BY id DESC LIMIT ?", limit))
end

function Service.in_progress(limit)
  limit = tonumber(limit) or 4
  return normalize(db.query("SELECT " .. columns .. " FROM media WHERE archived_at IS NULL AND library_status IN ('IN_PROGRESS','ON_HOLD') ORDER BY id DESC LIMIT ?", limit))
end

function Service.delete(id)
  db.query("BEGIN IMMEDIATE")
  local ok, err = pcall(function()
    local used_tags = db.query("SELECT tag_id FROM media_tag WHERE media_id = ?", id)
    db.query("DELETE FROM media_tag WHERE media_id = ?", id)
    db.query("DELETE FROM consumption_cycle WHERE media_id = ?", id)
    db.query("DELETE FROM external_identifier WHERE media_id = ?", id)
    db.query("DELETE FROM media_genre WHERE media_id = ?", id)
    db.query("DELETE FROM media WHERE id = ?", id)
    for _, row in ipairs(used_tags or {}) do
      db.query("DELETE FROM tag WHERE id = ? AND NOT EXISTS (SELECT 1 FROM media_tag WHERE tag_id = ?)", row.tag_id, row.tag_id)
    end
    db.query("COMMIT")
  end)
  if not ok then
    pcall(function() db.query("ROLLBACK") end)
    error(err)
  end
end

return Service
