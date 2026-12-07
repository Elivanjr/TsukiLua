-- Adaptador de capas. A integração local opcional fica em local/infra/covers.lua.
-- Em instalações publicadas, retorna apenas capas já fornecidas pelo usuário.
local ok, local_service = pcall(require, "local.infra.covers")
if ok and type(local_service) == "table" then
  return local_service
end

local Service = {}
Service.KINDS = { ANIME = true, MANGA = true }

function Service.positive_id(value)
  local id = tonumber(value)
  return id and id > 0 and math.floor(id) or nil
end

function Service.get_cover()
  return nil
end

function Service.get_cover_by_anilist()
  return nil
end

return Service
