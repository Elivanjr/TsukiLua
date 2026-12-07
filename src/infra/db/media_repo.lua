-- Persistência de obras (media) e de seus metadados. Só SQL; sem regra de negócio.
local db = require("src.infra.db.sqlite")

local M = {}

M.COLUMNS = [[id, title, original_title, synopsis, release_year, media_type,
  subtype, progress_unit, total_units, library_status, priority, score,
  comments_markdown, organizations_text, people_text, cover_path,
  first_completed_at, archived_at,
  (SELECT external_id FROM external_identifier
    WHERE media_id = media.id AND source = 'MAL' LIMIT 1) AS external_mal,
  (SELECT external_id FROM external_identifier
    WHERE media_id = media.id AND source = 'ANILIST' LIMIT 1) AS external_anilist]]

-- Colunas gravadas por INSERT e UPDATE, na mesma ordem dos parâmetros.
local WRITABLE = {
  "title", "original_title", "synopsis", "release_year", "media_type", "subtype",
  "progress_unit", "total_units", "library_status", "priority", "score",
  "comments_markdown", "cover_path",
}
local NULLABLE = {
  original_title = true, synopsis = true, release_year = true, subtype = true,
  total_units = true, score = true, comments_markdown = true, cover_path = true,
}

local function writable_params(values)
  local params = {}
  for i, name in ipairs(WRITABLE) do
    if NULLABLE[name] then params[i] = values[name] or db.NULL else params[i] = values[name] end
  end
  return params
end

local function placeholders(count)
  local marks = {}
  for i = 1, count do marks[i] = "?" end
  return table.concat(marks, ", ")
end

local function tag_ids_of(media_id)
  local ids = {}
  for _, row in ipairs(db.query("SELECT tag_id FROM media_tag WHERE media_id = ?", media_id) or {}) do
    ids[#ids + 1] = row.tag_id
  end
  return ids
end

-- Remove tags que deixaram de ser usadas por qualquer obra.
local function remove_orphan_tags(tag_ids)
  for _, tag_id in ipairs(tag_ids) do
    db.query("DELETE FROM tag WHERE id = ? AND NOT EXISTS (SELECT 1 FROM media_tag WHERE tag_id = ?)", tag_id, tag_id)
  end
end

function M.transaction(fn)
  db.transaction(fn)
end

function M.find_row(id)
  return db.query("SELECT " .. M.COLUMNS .. " FROM media WHERE id = ? AND archived_at IS NULL LIMIT 1", id)
end

function M.find_any_row(id)
  return db.query("SELECT " .. M.COLUMNS .. " FROM media WHERE id = ? LIMIT 1", id)
end

function M.count(where, params)
  return db.query("SELECT COUNT(*) AS total FROM media WHERE " .. where, unpack(params))
end

function M.page_rows(where, params, order, limit, offset)
  local page_params = {}
  for _, value in ipairs(params) do page_params[#page_params + 1] = value end
  page_params[#page_params + 1] = limit
  page_params[#page_params + 1] = offset
  return db.query("SELECT " .. M.COLUMNS .. " FROM media WHERE " .. where .. " ORDER BY " .. order .. " LIMIT ? OFFSET ?", unpack(page_params))
end

function M.insert(values)
  local result = db.query(
    "INSERT INTO media (" .. table.concat(WRITABLE, ", ") .. ") VALUES (" .. placeholders(#WRITABLE) .. ")",
    unpack(writable_params(values)))
  return result and result.insert_id
end

function M.update_row(id, values)
  local assignments = {}
  for i, name in ipairs(WRITABLE) do assignments[i] = name .. " = ?" end
  local params = writable_params(values)
  params[#params + 1] = id
  db.query("UPDATE media SET " .. table.concat(assignments, ", ") .. " WHERE id = ? AND archived_at IS NULL", unpack(params))
end

function M.set_archived(id, archived)
  db.query("UPDATE media SET archived_at = " .. (archived and "CURRENT_TIMESTAMP" or "NULL") .. " WHERE id = ?", id)
end

function M.recent_rows(limit)
  return db.query("SELECT " .. M.COLUMNS .. " FROM media WHERE archived_at IS NULL ORDER BY id DESC LIMIT ?", limit)
end

function M.in_progress_rows(limit)
  return db.query("SELECT " .. M.COLUMNS .. " FROM media WHERE archived_at IS NULL AND library_status IN ('IN_PROGRESS','ON_HOLD') ORDER BY RANDOM() LIMIT ?", limit)
end

-- Apaga a obra e seus vínculos. Deve rodar dentro de M.transaction.
function M.delete_row(id)
  local used_tags = tag_ids_of(id)
  db.query("DELETE FROM media_tag WHERE media_id = ?", id)
  db.query("DELETE FROM consumption_cycle WHERE media_id = ?", id)
  db.query("DELETE FROM external_identifier WHERE media_id = ?", id)
  db.query("DELETE FROM media_genre WHERE media_id = ?", id)
  db.query("DELETE FROM media WHERE id = ?", id)
  remove_orphan_tags(used_tags)
end

function M.metadata(id)
  local identifiers = db.query("SELECT source, external_id FROM external_identifier WHERE media_id = ?", id)
  local genres = db.query("SELECT genre_name FROM media_genre WHERE media_id = ? ORDER BY genre_name", id)
  local tags = db.query("SELECT t.name FROM tag t JOIN media_tag mt ON mt.tag_id=t.id WHERE mt.media_id = ? ORDER BY t.name", id)
  return { identifiers = identifiers or {}, genres = genres or {}, tags = tags or {} }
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

-- Reescreve identificadores, gêneros e tags da obra a partir dos textos do formulário.
function M.sync_metadata(id, values)
  local previous_tags = tag_ids_of(id)
  db.query("DELETE FROM external_identifier WHERE media_id = ?", id)
  if values.external_mal then
    db.query("INSERT INTO external_identifier (media_id, source, external_id) VALUES (?, 'MAL', ?)", id, values.external_mal)
  end
  if values.external_anilist then
    db.query("INSERT INTO external_identifier (media_id, source, external_id) VALUES (?, 'ANILIST', ?)", id, values.external_anilist)
  end
  db.query("DELETE FROM media_genre WHERE media_id = ?", id)
  for _, genre in ipairs(split_values(values.genres_text)) do
    db.query("INSERT OR IGNORE INTO media_genre (media_id, genre_name, source) VALUES (?, ?, 'MANUAL')", id, genre)
  end
  db.query("DELETE FROM media_tag WHERE media_id = ?", id)
  for _, name in ipairs(split_values(values.tags_text)) do
    db.query("INSERT INTO tag (name) VALUES (?) ON CONFLICT(name) DO NOTHING", name)
    local row = db.query("SELECT id FROM tag WHERE name = ?", name)
    if row and row[1] then db.query("INSERT OR IGNORE INTO media_tag (media_id, tag_id) VALUES (?, ?)", id, row[1].id) end
  end
  remove_orphan_tags(previous_tags)
end

return M
