local html = require("src.web.html")
local csrf = require("src.web.csrf")
local tags = require("src.application.tags")
local Controller = {}

function Controller.index(self)
  self.page_title = "Tags"
  self.nav_page = "tags"
  self.escape, self.url_encode = html.escape, html.url_encode
  self.csrf_token = csrf.generate_token(self)
  self.tags = tags.list()
  return { render = "pages.tags", layout = "layouts.app" }
end

return Controller
