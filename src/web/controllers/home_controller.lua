local library = require("src.application.library")
local Stats = require("src.application.stats")
local Media = require("src.domain.media")
local page_context = require("src.web.page")
local Controller = {}

function Controller.dashboard(self)
  self.statuses_options = Media.statuses
  self.stats, self.status_rows = Stats.summary()
  self.types = Stats.by_type()
  self.genres = Stats.by_genre(5)
  self.recent = library.recent(4)
  self.in_progress = library.in_progress(4)
  return page_context.render(self, "dashboard", "Dashboard", "dashboard")
end

function Controller.statistics(self)
  self.statuses_options = Media.statuses
  self.stats, self.status_rows = Stats.summary()
  self.cycles, self.cycle_total = Stats.cycles()
  self.types = Stats.by_type()
  self.genres = Stats.by_genre(12)
  self.scores = Stats.by_score()
  self.completed_years = Stats.completed_by_year()
  return page_context.render(self, "statistics", "Estatísticas", "statistics")
end

return Controller
