local Media = require("src.models.media")
local service = require("src.services.media_service")
local covers = require("src.services.cover_service")
local html = require("src.util.html")
local csrf = require("lapis.csrf")
local cycles = require("src.services.cycle_service")
local cjson = require("cjson.safe")

local Controller = {}

local function page(self, name)
  self.escape = html.escape
  self.url_encode = html.url_encode
  self.cover_url = function(_, item) return covers.cover_url(item) end
  self.csrf_token = csrf.generate_token(self)
  self.nav_page = (name == "library" and "library") or ((name == "media-form" and not self.media.id) and "new") or ""
  local titles = { library = "Biblioteca", ["media-details"] = "Detalhes da obra", ["media-delete"] = "Excluir obra", ["not-found"] = "Não encontrada" }
  self.page_title = name == "media-form" and (self.media.id and "Editar obra" or "Adicionar obra") or titles[name]
  self.media_types = Media.types
  self.type_options = Media.type_options
  self.units = Media.units
  self.unit_options = Media.unit_options
  self.statuses = Media.statuses
  self.status_options = Media.status_options
  self.priorities = Media.priorities
  self.priority_options = Media.priority_options
  self.subtypes = Media.subtypes
  self.subtypes_json = cjson.encode(Media.subtypes)
  return { render = "pages." .. name, layout = "layouts.app" }
end

local function csrf_rejected(self)
  if csrf.validate_token(self) then return false end
  return { status = 403, content_type = "text/plain; charset=utf-8", "Token de formulário inválido. Recarregue a página e tente novamente." }
end

local function form_values(params)
  local valid, values, errors = Media.validate(params or {})
  return valid, values, errors
end

function Controller.library(self)
  local filters = {
    q = type(self.params.q) == "string" and self.params.q or "",
    media_type = self.params.media_type or "",
    library_status = self.params.library_status or "",
    order = self.params.order or "recent",
  }
  filters.page = self.params.page
  local total
  self.media_items, total, self.current_page, self.page_size = service.list(filters)
  self.filters = filters
  self.total_count = total
  self.page_count = math.max(1, math.ceil(total / self.page_size))
  -- Helpers expostos ao Etlua recebem o widget como primeiro argumento.
  self.page_url = function(_, page)
    local pairs = { "page=" .. page }
    if filters.q ~= "" then pairs[#pairs + 1] = "q=" .. html.url_encode(filters.q) end
    if Media.types[filters.media_type] then pairs[#pairs + 1] = "media_type=" .. filters.media_type end
    if Media.statuses[filters.library_status] then pairs[#pairs + 1] = "library_status=" .. filters.library_status end
    if filters.order ~= "recent" then pairs[#pairs + 1] = "order=" .. filters.order end
    return "/library?" .. table.concat(pairs, "&")
  end
  return page(self, "library")
end

function Controller.new(self)
  self.media = {
    title = "", original_title = "", synopsis = "", release_year = "",
    media_type = "ANIME", subtype = "", progress_unit = "EPISODE",
    total_units = "", library_status = "PLANNED", priority = "NORMAL",
    score = "", comments_markdown = "",
    cover_path = "", external_mal = "", external_anilist = "", tags_text = "", genres_text = "",
  }
  return page(self, "media-form")
end

function Controller.create(self)
  local rejected = csrf_rejected(self)
  if rejected then return rejected end
  local valid, values, errors = form_values(self.params)
  if not valid then
    self.media, self.errors, self.form_action = values, errors, "/library"
    return page(self, "media-form")
  end
  local id = service.create(values)
  return { redirect_to = "/library/" .. tostring(id) }
end

function Controller.show(self)
  self.media = service.find(self.params.id)
  if not self.media then return { status = 404, render = "pages/not-found", layout = "layouts.app" } end
  self.media.cycles = cycles.list(self.media.id)
  return page(self, "media-details")
end

function Controller.archive(self)
  local rejected = csrf_rejected(self)
  if rejected then return rejected end
  local existing = service.find_any(self.params.id)
  if not existing then return { status = 404, render = "pages/not-found", layout = "layouts.app" } end
  service.archive(existing.id, self.params.action ~= "restore")
  return { redirect_to = "/library" }
end

function Controller.start_cycle(self)
  local rejected = csrf_rejected(self)
  if rejected then return rejected end
  local existing = service.find(self.params.id)
  if not existing then return { status = 404, render = "pages/not-found", layout = "layouts.app" } end
  cycles.start(existing.id, self.params.cycle_status or "IN_PROGRESS", tonumber(self.params.progress_value) or 0)
  return { redirect_to = "/library/" .. tostring(existing.id) }
end

function Controller.edit(self)
  self.media = service.find(self.params.id)
  if not self.media then return { status = 404, render = "pages/not-found", layout = "layouts.app" } end
  self.form_action = "/library/" .. tostring(self.media.id) .. "/update"
  return page(self, "media-form")
end

function Controller.update(self)
  local rejected = csrf_rejected(self)
  if rejected then return rejected end
  local existing = service.find(self.params.id)
  if not existing then return { status = 404, render = "pages/not-found", layout = "layouts.app" } end
  local valid, values, errors = form_values(self.params)
  if not valid then
    values.id = existing.id
    self.media, self.errors = values, errors
    self.form_action = "/library/" .. tostring(existing.id) .. "/update"
    return page(self, "media-form")
  end
  service.update(existing.id, values)
  return { redirect_to = "/library/" .. tostring(existing.id) }
end

function Controller.confirm_delete(self)
  self.media = service.find(self.params.id)
  if not self.media then return { status = 404, render = "pages/not-found", layout = "layouts.app" } end
  return page(self, "media-delete")
end

local function serve_cover(path, mime_type)
  if not path then
    return { status = 404, layout = false, content_type = "text/plain; charset=utf-8", "Capa não encontrada." }
  end
  local file = io.open(path, "rb")
  if not file then
    return { status = 404, layout = false, content_type = "text/plain; charset=utf-8", "Capa não encontrada." }
  end
  local bytes = file:read("*a")
  file:close()
  return {
    layout = false,
    content_type = mime_type or "application/octet-stream",
    headers = { ["Cache-Control"] = "public, max-age=2592000" },
    bytes,
  }
end

function Controller.cover(self)
  local path, mime_type = covers.get_cover(self.params.media_type, self.params.mal_id)
  return serve_cover(path, mime_type)
end

function Controller.cover_anilist(self)
  local path, mime_type = covers.get_cover_by_anilist(self.params.media_type, self.params.anilist_id)
  return serve_cover(path, mime_type)
end

function Controller.delete(self)
  local rejected = csrf_rejected(self)
  if rejected then return rejected end
  local existing = service.find(self.params.id)
  if not existing then return { status = 404, render = "pages/not-found", layout = "layouts.app" } end
  service.delete(existing.id)
  return { redirect_to = "/library" }
end

return Controller
