-- Casos de uso de importação de listas do MyAnimeList.
local Media = require("src.domain.media")
local library = require("src.application.library")
local mal_xml = require("src.infra.mal_xml")
local repo = require("src.infra.db.import_repo")

local M = {}

local MAX_ITEMS = 2000

-- MAL usa "0" para "não informado". Não é um valor real.
local function zero_is_unknown(value)
  if value == "0" then return nil end
  return value
end

-- Media.validate só lê campos string; contagens numéricas precisam virar texto.
local function positive_count_text(value)
  if type(value) == "number" and value > 0 then return tostring(value) end
  return ""
end

local function date_or_nil(value)
  return value and value ~= "" and value ~= "0000-00-00" and value or nil
end

local function priority_or_normal(value)
  value = (value or ""):upper()
  if value == "LOW" then return "LOW" end
  if value == "HIGH" then return "HIGH" end
  return "NORMAL"
end

local function merge_comments(primary, secondary)
  primary, secondary = primary or "", secondary or ""
  if primary == "" then return secondary ~= "" and secondary or nil end
  if secondary == "" or secondary == primary then return primary end
  return primary .. "\n\n" .. secondary
end

local CYCLE_STATUSES = { IN_PROGRESS = true, ON_HOLD = true, DROPPED = true, COMPLETED = true }

local STATUS_MAP = {
  ANIME = { Watching = "IN_PROGRESS", Completed = "COMPLETED", ["On-Hold"] = "ON_HOLD", Dropped = "DROPPED", ["Plan to Watch"] = "PLANNED" },
  MANGA = { Reading = "IN_PROGRESS", Completed = "COMPLETED", ["On-Hold"] = "ON_HOLD", Dropped = "DROPPED", ["Plan to Read"] = "PLANNED" },
}

-- Lê um ou mais XMLs. Devolve as entradas ou nil e a mensagem de erro.
function M.read_mal_xml(files, per_file_limit)
  local entries = {}
  for _, name in ipairs({ "anime_xml", "manga_xml" }) do
    local file = files[name]
    local content = type(file) == "table" and file.content or nil
    if content ~= nil and type(content) ~= "string" then
      return nil, "O conteúdo de " .. name .. " não chegou como texto."
    end
    if type(content) == "string" then
      local parsed, message = mal_xml.parse(content, MAX_ITEMS)
      if not parsed then return nil, message end
      for index, entry in ipairs(parsed) do
        if not per_file_limit or index <= per_file_limit then entries[#entries + 1] = entry end
      end
    end
  end
  if #entries == 0 then return nil, "Selecione pelo menos um XML exportado pelo MyAnimeList." end
  if #entries > MAX_ITEMS then return nil, "A importação excede o limite de 2.000 itens." end
  return entries
end

-- Grava as entradas. Devolve o resumo ou nil e a mensagem de erro.
function M.import_mal_xml(entries)
  local imported, skipped, invalid = 0, 0, 0
  local ok, err = pcall(repo.transaction, function()
    for _, entry in ipairs(entries) do
      local f, kind = entry.fields, entry.kind
      local title = f[kind == "ANIME" and "series_title" or "manga_title"]
      local mal_id = tonumber(f[kind == "ANIME" and "series_animedb_id" or "manga_mangadb_id"])
      local status = STATUS_MAP[kind][f.my_status or ""]
      if not title or title == "" or not status then
        invalid = invalid + 1
      elseif mal_id and repo.find_by_mal_id(mal_id) then
        skipped = skipped + 1
      else
        local watched = tonumber(zero_is_unknown(f[kind == "ANIME" and "my_watched_episodes" or "my_read_chapters"] or "") or "") or 0
        local started_at, finished_at = date_or_nil(f.my_start_date), date_or_nil(f.my_finish_date)
        local valid, values = Media.validate({
          title = title,
          media_type = kind,
          progress_unit = kind == "ANIME" and "EPISODE" or "CHAPTER",
          total_units = zero_is_unknown(f[kind == "ANIME" and "series_episodes" or "manga_chapters"] or ""),
          library_status = status,
          priority = priority_or_normal(f.my_priority),
          score = zero_is_unknown(f.my_score or ""),
          external_mal = mal_id and tostring(mal_id) or "",
          tags_text = "",
          comments_markdown = merge_comments(f.my_comments, f.my_tags),
        })
        if valid then
          local id = library.create(values)
          -- Só status de ciclo entram em consumption_cycle. "Plan to Watch" (PLANNED)
          -- é obra na lista, não ciclo: importa sem ciclo, mesmo com progresso ou data.
          if CYCLE_STATUSES[status] and (started_at or finished_at or watched > 0) then
            repo.add_cycle(id, status, watched, started_at, finished_at)
          end
          if status == "COMPLETED" and finished_at then
            repo.set_first_completed(id, finished_at)
          end
          imported = imported + 1
        else
          invalid = invalid + 1
        end
      end
    end
  end)
  if not ok then return nil, tostring(err) end
  return { imported = imported, skipped = skipped, invalid = invalid, total = #entries }
end

-- Importa o objeto da API Jikan. Devolve o id, ou nil e o erro (texto ou tabela de erros).
function M.import_mal_json(data)
  if type(data) ~= "table" or not data.mal_id or not data.title then
    return nil, "JSON do MAL inválido. Envie um objeto com mal_id e title."
  end
  local genres = {}
  for _, genre in ipairs(data.genres or {}) do genres[#genres + 1] = genre.name end
  local valid, values, errors = Media.validate({
    title = data.title, original_title = data.title_japanese, synopsis = data.synopsis,
    media_type = "ANIME", progress_unit = "EPISODE",
    total_units = positive_count_text(data.episodes),
    library_status = "PLANNED", priority = "NORMAL",
    score = data.score and data.score ~= 0 and tostring(math.floor(data.score + 0.5)) or "",
    external_mal = tostring(data.mal_id),
    cover_path = data.images and data.images.jpg and data.images.jpg.large_image_url or "",
    genres_text = table.concat(genres, ", "),
  })
  if not valid then return nil, errors end
  return library.create(values)
end

return M
