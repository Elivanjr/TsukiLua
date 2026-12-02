-- Caso de uso: biblioteca de obras (listar, buscar, criar, editar, arquivar, excluir).
local Media = require("src.domain.media")
local repo = require("src.infra.db.media_repo")

local M = {}

local PAGE_SIZE = 24

local ORDERING = {
  recent = "id DESC", title = "title ASC, id DESC", score = "score DESC, title ASC",
}

-- Campos que a tela espera como texto, mesmo quando o banco guarda NULL.
local TEXT_FIELDS = {
  "original_title", "synopsis", "subtype", "release_year", "total_units",
  "score", "comments_markdown", "organizations_text", "people_text",
  "cover_path", "first_completed_at", "archived_at",
}

function M.list(filters)
  filters = filters or {}
  local page = type(filters.page) == "string" and tonumber(filters.page) or 1
  if page < 1 then page = 1 end
  page = math.floor(page)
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
  local order = ORDERING[filters.order] or ORDERING.recent
  local where = table.concat(clauses, " AND ")
  local count = repo.count(where, params)
  local total = tonumber(count[1].total) or 0
  page = math.min(page, math.max(1, math.ceil(total / PAGE_SIZE)))
  local items = repo.page_rows(where, params, order, PAGE_SIZE, (page - 1) * PAGE_SIZE)
  return items, total, page, PAGE_SIZE
end

function M.find(id)
  local rows = repo.find_row(id)
  if not rows or not rows[1] then return nil end
  local item = rows[1]
  for _, key in ipairs(TEXT_FIELDS) do
    if item[key] == nil then item[key] = "" end
  end
  local metadata = M.metadata(id)
  item.external_mal, item.external_anilist = metadata.external_mal, metadata.external_anilist
  item.tags_text, item.genres_text = table.concat(metadata.tags, ", "), table.concat(metadata.genres, ", ")
  return item
end

function M.find_any(id)
  local rows = repo.find_any_row(id)
  if not rows or not rows[1] then return nil end
  return rows[1]
end

-- Recebe valores já validados por Media.validate.
function M.create(values)
  local id = repo.insert(values)
  assert(id, "SQLite não retornou o identificador da obra.")
  repo.sync_metadata(id, values)
  return id
end

function M.update(id, values)
  repo.update_row(id, values)
  repo.sync_metadata(id, values)
end

function M.archive(id, archived)
  repo.set_archived(id, archived)
end

function M.recent(limit)
  return repo.recent_rows(tonumber(limit) or 4)
end

function M.in_progress(limit)
  return repo.in_progress_rows(tonumber(limit) or 4)
end

function M.delete(id)
  repo.transaction(function() repo.delete_row(id) end)
end

-- Metadados em formato de tela: identificadores externos, gêneros e tags.
function M.metadata(id)
  local raw = repo.metadata(id)
  local result = { tags = {}, genres = {}, external_mal = nil, external_anilist = nil }
  for _, row in ipairs(raw.identifiers) do result["external_" .. row.source:lower()] = row.external_id end
  for _, row in ipairs(raw.genres) do result.genres[#result.genres + 1] = row.genre_name end
  for _, row in ipairs(raw.tags) do result.tags[#result.tags + 1] = row.name end
  return result
end

return M
