local db = require("database.sqlite")
local html = require("src.util.html")
local csrf = require("lapis.csrf")
local Controller = {}

function Controller.index(self)
  self.page_title = "Tags"
  self.nav_page = "tags"
  self.escape, self.url_encode = html.escape, html.url_encode
  self.csrf_token = csrf.generate_token(self)
  self.tags = db.query("SELECT t.id, t.name, COUNT(mt.media_id) total FROM tag t LEFT JOIN media_tag mt ON mt.tag_id=t.id GROUP BY t.id, t.name ORDER BY t.name")
  return { render = "pages.tags", layout = "layouts.app" }
end

return Controller
