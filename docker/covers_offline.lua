-- Implementação usada na imagem publicada: sem chamadas a APIs externas.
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
