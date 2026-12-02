local db = require("database.sqlite")
local cjson = require("cjson.safe")
local csrf = require("lapis.csrf")
local Media = require("src.models.media")
local media_service = require("src.services.media_service")
local mal_xml = require("src.importers.mal_xml")
local Controller = {}

local function log_upload(name, content)
  if not ngx or not ngx.log then return end
  local length = type(content) == "string" and #content or 0
  local preview = type(content) == "string" and content:sub(1, 200) or "<não textual>"
  ngx.log(ngx.WARN, "MAL XML upload ", name, ": type=", type(content), " length=", length, " first200=", preview)
end

local function zero_is_unknown(value)
  return value == "0" and nil or value
end

local function date_or_nil(value)
  return value and value ~= "" and value ~= "0000-00-00" and value or nil
end

local function priority_or_normal(value)
  value = (value or ""):upper()
  return value == "LOW" and "LOW" or value == "HIGH" and "HIGH" or "NORMAL"
end

local function merge_comments(primary, secondary)
  primary, secondary = primary or "", secondary or ""
  if primary == "" then return secondary ~= "" and secondary or nil end
  if secondary == "" or secondary == primary then return primary end
  return primary .. "\n\n" .. secondary
end

local function render_xml_form(self)
  self.page_title = "Importar XML do MAL"
  self.nav_page = "settings"
  self.csrf_token = csrf.generate_token(self)
  return { render = "pages.import-mal", layout = "layouts.app" }
end

local function reject(self)
  if csrf.validate_token(self) then return nil end
  return { status = 403, content_type = "text/plain; charset=utf-8", "Token de formulário inválido." }
end

function Controller.export(self)
  local result = {}
  for _, table_name in ipairs({ "media", "consumption_cycle", "external_identifier", "media_genre", "tag", "media_tag" }) do
    result[table_name] = db.query("SELECT * FROM " .. table_name)
  end
  return { json = result, headers = { ["Content-Disposition"] = "attachment; filename=tsukimi-backup.json" } }
end

function Controller.import(self)
  local rejected = reject(self)
  if rejected then return rejected end
  local payload = cjson.decode(self.params.backup or "")
  if not payload or type(payload.media) ~= "table" then return { status = 400, content_type = "text/plain", "Backup JSON inválido." } end
  db.query("BEGIN IMMEDIATE")
  local ok, err = pcall(function()
    for _, item in ipairs(payload.media) do
      db.query("INSERT INTO media (id,title,original_title,synopsis,release_year,media_type,subtype,progress_unit,total_units,library_status,priority,score,comments_markdown,cover_path,first_completed_at,archived_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET title=excluded.title, original_title=excluded.original_title, synopsis=excluded.synopsis, cover_path=excluded.cover_path, archived_at=excluded.archived_at", item.id,item.title,item.original_title,item.synopsis,item.release_year,item.media_type,item.subtype,item.progress_unit,item.total_units,item.library_status,item.priority,item.score,item.comments_markdown,item.cover_path,item.first_completed_at,item.archived_at)
    end
    for _, item in ipairs(payload.tag or {}) do db.query("INSERT OR IGNORE INTO tag (id, name) VALUES (?, ?)", item.id, item.name) end
    for _, item in ipairs(payload.consumption_cycle or {}) do db.query("INSERT OR IGNORE INTO consumption_cycle (id, media_id, cycle_number, status, progress_value, started_at, finished_at) VALUES (?, ?, ?, ?, ?, ?, ?)", item.id,item.media_id,item.cycle_number,item.status,item.progress_value,item.started_at,item.finished_at) end
    for _, item in ipairs(payload.external_identifier or {}) do db.query("INSERT OR IGNORE INTO external_identifier (id, media_id, source, external_id) VALUES (?, ?, ?, ?)", item.id,item.media_id,item.source,item.external_id) end
    for _, item in ipairs(payload.media_genre or {}) do db.query("INSERT OR IGNORE INTO media_genre (id, media_id, genre_name, source) VALUES (?, ?, ?, ?)", item.id,item.media_id,item.genre_name,item.source) end
    for _, item in ipairs(payload.media_tag or {}) do db.query("INSERT OR IGNORE INTO media_tag (media_id, tag_id) VALUES (?, ?)", item.media_id,item.tag_id) end
    db.query("COMMIT")
  end)
  if not ok then pcall(function() db.query("ROLLBACK") end); return { status = 400, content_type = "text/plain", tostring(err) } end
  return { redirect_to = "/library" }
end

-- Importa o JSON salvo da API pública do Jikan/MAL. Assim a aplicação continua
-- local: o usuário baixa o JSON no navegador e o envia para este endpoint.
function Controller.import_mal(self)
  local rejected = reject(self)
  if rejected then return rejected end
  local payload = cjson.decode(self.params.mal_json or "")
  local data = payload and (payload.data or payload)
  if type(data) ~= "table" or not data.mal_id or not data.title then
    return { status = 400, content_type = "text/plain", "JSON do MAL inválido. Envie um objeto com mal_id e title." }
  end
  local valid, values, errors = Media.validate({
    title = data.title, original_title = data.title_japanese, synopsis = data.synopsis,
    media_type = "ANIME", progress_unit = "EPISODE", total_units = data.episodes == 0 and nil or data.episodes,
    library_status = "PLANNED", priority = "NORMAL", score = data.score and data.score ~= 0 and tostring(math.floor(data.score + 0.5)) or "",
    external_mal = tostring(data.mal_id), cover_path = data.images and data.images.jpg and data.images.jpg.large_image_url or "",
    genres_text = data.genres and table.concat((function() local x={} for _, v in ipairs(data.genres) do x[#x+1]=v.name end return x end)(), ", ") or "",
  })
  if not valid then return { status = 400, json = { errors = errors } } end
  local id = media_service.create(values)
  return { redirect_to = "/library/" .. tostring(id) }
end

function Controller.mal_xml_form(self)
  return render_xml_form(self)
end

function Controller.import_mal_xml(self)
  local rejected = reject(self)
  if rejected then return rejected end
  local entries = {}
  local per_file_limit = tonumber(self.params.limit)
  if per_file_limit and (per_file_limit < 1 or per_file_limit > 2000) then per_file_limit = nil end
  for _, name in ipairs({ "anime_xml", "manga_xml" }) do
    local file = self.params[name]
    local content = type(file) == "table" and file.content or nil
    log_upload(name, content)
    if content ~= nil and type(content) ~= "string" then
      self.import_error = "O conteúdo de " .. name .. " não chegou como texto."; return render_xml_form(self)
    end
    if type(content) == "string" then
      local parsed, message = mal_xml.parse(content, 2000)
      if not parsed then self.import_error = message; return render_xml_form(self) end
      for index, entry in ipairs(parsed) do
        if not per_file_limit or index <= per_file_limit then entries[#entries + 1] = entry end
      end
    end
  end
  if #entries == 0 then self.import_error = "Selecione pelo menos um XML exportado pelo MyAnimeList."; return render_xml_form(self) end
  if #entries > 2000 then self.import_error = "A importação excede o limite de 2.000 itens."; return render_xml_form(self) end

  local status_map = {
    ANIME = { Watching = "IN_PROGRESS", Completed = "COMPLETED", ["On-Hold"] = "ON_HOLD", Dropped = "DROPPED", ["Plan to Watch"] = "PLANNED" },
    MANGA = { Reading = "IN_PROGRESS", Completed = "COMPLETED", ["On-Hold"] = "ON_HOLD", Dropped = "DROPPED", ["Plan to Read"] = "PLANNED" },
  }
  local imported, skipped, invalid = 0, 0, 0
  db.query("BEGIN IMMEDIATE")
  local ok, err = pcall(function()
    for _, entry in ipairs(entries) do
      local f, kind = entry.fields, entry.kind
      local title = f[kind == "ANIME" and "series_title" or "manga_title"]
      local mal_id = tonumber(f[kind == "ANIME" and "series_animedb_id" or "manga_mangadb_id"])
      local status = status_map[kind][f.my_status or ""]
      if not title or title == "" or not status then
        invalid = invalid + 1
      else
        local existing = mal_id and db.query("SELECT media_id FROM external_identifier WHERE source = 'MAL' AND external_id = ? LIMIT 1", tostring(mal_id))
        if existing and existing[1] then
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
            local id = media_service.create(values)
            if started_at or finished_at or watched > 0 then
              local cycle_status = status == "COMPLETED" and "COMPLETED" or status
              db.query("INSERT INTO consumption_cycle (media_id, cycle_number, status, progress_value, started_at, finished_at) VALUES (?, 1, ?, ?, ?, ?)", id, cycle_status, watched, started_at, finished_at)
            end
            if status == "COMPLETED" and finished_at then
              db.query("UPDATE media SET first_completed_at = ? WHERE id = ?", finished_at, id)
            end
            imported = imported + 1
          else
            invalid = invalid + 1
          end
        end
      end
    end
    db.query("COMMIT")
  end)
  if not ok then pcall(function() db.query("ROLLBACK") end); self.import_error = "A importação falhou: " .. tostring(err); return render_xml_form(self) end
  self.import_result = { imported = imported, skipped = skipped, invalid = invalid, total = #entries }
  return render_xml_form(self)
end

return Controller
