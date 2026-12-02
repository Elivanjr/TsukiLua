-- Pinos de view (R3): cada página precisa renderizar com o contexto que o controller monta.
-- Renderiza os templates Etlua reais; campo faltando vira erro de template.
local H = require("spec.helper")
local etlua = require("etlua")
local service = require("src.application.library")
local Media = require("src.domain.media")
local home = require("src.web.controllers.home_controller")
local media = require("src.web.controllers.media_controller")
local tags = require("src.web.controllers.tags_controller")
local settings = require("src.web.controllers.settings_controller")
local tools = require("src.web.controllers.tools_controller")

-- Campos opcionais de propósito. O template trata a ausência:
--   form_action  -> media-form.etlua: `form_action or '/library'`
--   import_error  -> import-mal.etlua: `if import_error then ... end`
--   import_result -> import-mal.etlua: `if import_result then ... end`
--   errors        -> media-form.etlua: `if errors and next(errors) then ... end`
local OPTIONAL = { form_action = true, import_error = true, import_result = true, errors = true }

local function render_view(name, self)
  local f = assert(io.open("views/pages/" .. name .. ".etlua", "r"))
  local source = f:read("*a")
  f:close()
  -- Campo ausente no contexto é erro, não nil silencioso: é assim que um pino quebrado aparece.
  local env = setmetatable({}, { __index = function(_, key)
    local value = self[key]
    if value ~= nil then return value end
    if _G[key] ~= nil then return _G[key] end
    if OPTIONAL[key] then return nil end
    error("pino de view ausente: " .. tostring(key) .. " em " .. name, 0)
  end })
  local template = etlua.compile(source)
  return template(env)
end

local function seed(title)
  local _, v = Media.validate({ title = title, media_type = "ANIME", progress_unit = "EPISODE", library_status = "IN_PROGRESS", priority = "NORMAL", tags_text = "t", genres_text = "Drama", external_mal = "1", score = "8" })
  return service.create(v)
end

describe("pinos de view", function()
  before_each(function() H.reset() end)

  it("dashboard renderiza", function()
    seed("Um")
    local self = H.bare_request({})
    local res = home.dashboard(self)
    assert.is_string(render_view("dashboard", self))
    assert.equals("pages.dashboard", res.render)
  end)

  it("statistics renderiza", function()
    seed("Um")
    local self = H.bare_request({})
    home.statistics(self)
    assert.is_string(render_view("statistics", self))
  end)

  it("library renderiza", function()
    seed("Um")
    local self = H.bare_request({})
    media.library(self)
    assert.is_string(render_view("library", self))
  end)

  it("media-form (novo) renderiza", function()
    local self = H.bare_request({})
    media.new(self)
    assert.is_string(render_view("media-form", self))
  end)

  it("media-details renderiza", function()
    local id = seed("Detalhe")
    local self = H.bare_request({ id = tostring(id) })
    media.show(self)
    assert.is_string(render_view("media-details", self))
  end)

  it("tags renderiza", function()
    seed("Com tag")
    local self = H.bare_request({})
    tags.index(self)
    assert.is_string(render_view("tags", self))
  end)

  it("settings renderiza", function()
    local self = H.bare_request({})
    settings.index(self)
    assert.is_string(render_view("settings", self))
  end)

  it("import-mal renderiza após importação", function()
    local self = H.request({})
    tools.mal_xml_form(self)
    assert.is_string(render_view("import-mal", self))
  end)
end)
