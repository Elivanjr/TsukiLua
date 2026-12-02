-- Apresentação: URL pública da capa de uma obra (rota local ou arquivo em cache).
local covers = require("src.infra.covers")

local M = {}

function M.cover_url(item)
  if type(item) ~= "table" then return nil end
  if type(item.cover_path) == "string" and item.cover_path ~= "" then
    return item.cover_path
  end
  local kind = type(item.media_type) == "string" and covers.KINDS[item.media_type] and item.media_type:lower()
  if not kind then return nil end
  local mal_id = covers.positive_id(item.external_mal)
  if mal_id then
    return "/covers/" .. kind .. "/" .. tostring(mal_id)
  end
  local anilist_id = covers.positive_id(item.external_anilist)
  if anilist_id then
    return "/covers/anilist/" .. kind .. "/" .. tostring(anilist_id)
  end
  return nil
end

return M
