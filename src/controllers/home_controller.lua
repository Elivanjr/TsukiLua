local Service = require("src.services.media_service")
local Stats = require("src.services.stats_service")
local covers = require("src.services.cover_service")
local Media = require("src.models.media")
local html = require("src.util.html")
local csrf = require("lapis.csrf")
local Controller = {}

local function page(self, name, title, nav)
  self.page_title = title
  self.nav_page = nav
  self.escape, self.url_encode = html.escape, html.url_encode
  self.cover_url = function(_, item) return covers.cover_url(item) end
  self.csrf_token = csrf.generate_token(self)
  self.media_types = Media.types
  self.type_options, self.status_options = Media.type_options, Media.status_options
  self.units, self.unit_options = Media.units, Media.unit_options
  self.statuses, self.status_options = Media.statuses, Media.status_options
  self.priorities, self.priority_options = Media.priorities, Media.priority_options
  self.subtypes = Media.subtypes
  return { render = "pages." .. name, layout = "layouts.app" }
end

function Controller.dashboard(self)
  self.media_types = Media.types
  self.statuses_options = Media.statuses
  self.stats, self.status_rows = Stats.summary()
  self.types = Stats.by_type()
  self.genres = Stats.by_genre(5)
  self.recent = Service.recent(4)
  self.in_progress = Service.in_progress(4)
  return page(self, "dashboard", "Dashboard", "dashboard")
end

function Controller.statistics(self)
  self.media_types, self.statuses_options = Media.types, Media.statuses
  self.stats, self.status_rows = Stats.summary()
  self.cycles, self.cycle_total = Stats.cycles()
  self.types = Stats.by_type()
  self.genres = Stats.by_genre(12)
  self.scores = Stats.by_score()
  self.completed_years = Stats.completed_by_year()
  return page(self, "statistics", "Estatísticas", "statistics")
end

return Controller
