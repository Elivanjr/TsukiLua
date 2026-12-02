-- Parser restrito para XML exportado pelo MyAnimeList.
local M = {}
local named = { lt = "<", gt = ">", amp = "&", quot = '"', apos = "'" }

local function utf8_char(n)
  if n < 0x80 then return string.char(n) end
  if n < 0x800 then return string.char(0xc0 + math.floor(n / 64), 0x80 + n % 64) end
  if n < 0x10000 then return string.char(0xe0 + math.floor(n / 4096), 0x80 + math.floor(n / 64) % 64, 0x80 + n % 64) end
  return string.char(0xf0 + math.floor(n / 262144), 0x80 + math.floor(n / 4096) % 64, 0x80 + math.floor(n / 64) % 64, 0x80 + n % 64)
end

local function decode(text)
  text = text:gsub("<!%[CDATA%[(.-)%]%]>", "%1")
  return text:gsub("&(#?%w+);", function(name)
    if name:sub(1, 1) ~= "#" then return named[name] or ("&" .. name .. ";") end
    local n = name:sub(2, 2):lower() == "x" and tonumber(name:sub(3), 16) or tonumber(name:sub(2))
    return n and n > 0 and n <= 0x10ffff and utf8_char(n) or ""
  end)
end

local function fields(block)
  local result = {}
  for name, value in block:gmatch("<([%w_]+)>(.-)</%1>") do result[name] = decode(value) end
  return result
end

function M.parse(xml, max_items)
  if type(xml) ~= "string" then return nil, "O conteúdo do XML não chegou como texto." end
  xml = xml:gsub("^\239\187\191", "")
  if #xml > 5 * 1024 * 1024 then return nil, "Cada arquivo XML deve ter no máximo 5 MB." end
  local lower = xml:lower()
  if lower:find("<!doctype", 1, true) or lower:find("<!entity", 1, true) then return nil, "DTD e entidades externas não são aceitos." end
  local result = {}
  for block in xml:gmatch("<anime[^>]*>(.-)</anime%s*>") do result[#result + 1] = { kind = "ANIME", fields = fields(block) } end
  for block in xml:gmatch("<manga[^>]*>(.-)</manga%s*>") do result[#result + 1] = { kind = "MANGA", fields = fields(block) } end
  for block in xml:gmatch("<item[^>]*>(.-)</item%s*>") do
    local item = fields(block)
    if item.series_title or item.series_animedb_id then
      result[#result + 1] = { kind = "ANIME", fields = item }
    elseif item.manga_title or item.manga_mangadb_id then
      result[#result + 1] = { kind = "MANGA", fields = item }
    end
  end
  if #result > (max_items or 2000) then return nil, "O arquivo excede o limite de itens permitido." end
  if #result == 0 then return nil, "O XML não contém itens anime ou mangá reconhecíveis." end
  return result
end

return M
