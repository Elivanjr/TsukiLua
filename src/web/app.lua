-- Rotas da aplicação. Mesmos caminhos e métodos da versão Lapis.
-- Padrões de caminho usam `:nome` para parâmetros; a ordem importa (`/library/new`
-- antes de `/library/:id`).
local turbo = require("turbo")
local adapter = require("src.web.adapter")
local media = require("src.web.controllers.media_controller")
local home = require("src.web.controllers.home_controller")
local tags = require("src.web.controllers.tags_controller")
local settings = require("src.web.controllers.settings_controller")
local tools = require("src.web.controllers.tools_controller")

local M = {}

local function health()
  return { json = { status = "ok", application = "TsukiLua" } }
end

local function favicon()
  local file = io.open("static/images/favicon.png", "rb")
  if not file then return { status = 404, "" } end
  local bytes = file:read("*a")
  file:close()
  return { content_type = "image/png", bytes }
end

local ROUTES = {
  { "GET", "/", function() return { redirect_to = "/library" } end },
  { "GET", "/health", health },
  { "POST", "/health", health },
  { "GET", "/favicon.ico", favicon },

  { "GET", "/library", media.library },
  { "GET", "/dashboard", home.dashboard },
  { "GET", "/statistics", home.statistics },
  { "GET", "/tags", tags.index },
  { "GET", "/settings", settings.index },
  { "GET", "/backup/export", tools.export },
  { "POST", "/backup/import", tools.import },
  { "POST", "/import/mal", tools.import_mal },
  { "GET", "/import/mal/xml", tools.mal_xml_form },
  { "POST", "/import/mal/xml", tools.import_mal_xml },
  { "GET", "/library/new", media.new },
  { "POST", "/library", media.create },
  { "GET", "/library/:id/delete", media.confirm_delete },
  { "POST", "/library/:id/delete", media.delete },
  { "GET", "/library/:id/edit", media.edit },
  { "POST", "/library/:id/update", media.update },
  { "POST", "/library/:id/archive", media.archive },
  { "POST", "/library/:id/cycles", media.start_cycle },
  { "GET", "/library/:id", media.show },
  { "GET", "/covers/:media_type/:mal_id", media.cover },
  { "GET", "/covers/anilist/:media_type/:anilist_id", media.cover_anilist },
}

-- Converte `/covers/:media_type/:mal_id` em padrão Lua e lista os nomes na ordem das capturas.
local function compile(path)
  local names = {}
  local escaped = path:gsub("([%.%-%+%*%?%[%]%^%$%%])", "%%%1")
  -- Nomes de parâmetro podem ter underscore (:media_type); %w sozinho não casa "_".
  local pattern = escaped:gsub(":([%w_]+)", function(name)
    names[#names + 1] = name
    return "([^/]+)"
  end)
  return "^" .. pattern .. "$", names
end

function M.build()
  local groups, order = {}, {}
  for _, route in ipairs(ROUTES) do
    local pattern, names = compile(route[2])
    local group = groups[pattern]
    if not group then
      group = { names = names, methods = {} }
      groups[pattern] = group
      order[#order + 1] = pattern
    end
    group.methods[route[1]] = route[3]
  end

  local handlers = {
    { "^/static/(.*)$", turbo.web.StaticFileHandler, "static/" },
  }
  for _, pattern in ipairs(order) do
    handlers[#handlers + 1] = { pattern, adapter.Handler, groups[pattern] }
  end
  return turbo.web.Application:new(handlers)
end

return M
