local repo = require("src.infra.db.tag_repo")

local M = {}

function M.list()
  return repo.list_with_counts()
end

return M
