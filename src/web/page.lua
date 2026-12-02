-- Contexto comum das páginas HTML: campos que os templates Etlua leem.
local csrf = require("src.web.csrf")
local cjson = require("cjson.safe")
local covers = require("src.web.covers")
local Media = require("src.domain.media")
local html = require("src.web.html")

local M = {}

-- Define o contexto da página e devolve a resposta de render.
function M.render(self, name, title, nav)
  self.page_title = title
  self.nav_page = nav
  self.escape, self.url_encode = html.escape, html.url_encode
  -- Chamado no template como cover_url(item), sem dois-pontos.
  self.cover_url = function(item) return covers.cover_url(item) end
  self.csrf_token = csrf.generate_token(self)
  self.media_types, self.type_options = Media.types, Media.type_options
  self.units, self.unit_options = Media.units, Media.unit_options
  self.statuses, self.status_options = Media.statuses, Media.status_options
  self.priorities, self.priority_options = Media.priorities, Media.priority_options
  self.subtypes, self.subtypes_json = Media.subtypes, cjson.encode(Media.subtypes)
  return { render = "pages." .. name, layout = "layouts.app" }
end

return M
