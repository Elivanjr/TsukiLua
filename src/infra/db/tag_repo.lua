local db = require("src.infra.db.sqlite")

local M = {}

function M.list_with_counts()
  return db.query("SELECT t.id, t.name, COUNT(mt.media_id) total FROM tag t LEFT JOIN media_tag mt ON mt.tag_id=t.id GROUP BY t.id, t.name ORDER BY t.name")
end

return M
