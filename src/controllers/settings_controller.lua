local Controller = {}
local html = require("src.util.html")
local csrf = require("lapis.csrf")

function Controller.index(self)
  self.page_title = "Configurações"
  self.nav_page = "settings"
  self.escape = html.escape
  self.url_encode = html.url_encode
  self.csrf_token = require("lapis.csrf").generate_token(self)
  return { render = "pages.settings", layout = "layouts.app" }
end

return Controller
