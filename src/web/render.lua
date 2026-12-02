-- Renderização de páginas Etlua com layout. Campos ausentes no contexto viram nil,
-- como no Lapis; a biblioteca global (ipairs, math etc.) fica disponível.
local etlua = require("etlua")

local M = {}

local compiled = {}

local function load_template(name)
  local key = (name:gsub("%.", "/"))
  if not compiled[key] then
    local file = assert(io.open("views/" .. key .. ".etlua", "r"))
    local source = file:read("*a")
    file:close()
    compiled[key] = etlua.compile(source)
  end
  return compiled[key]
end

local function env_for(ctx, overrides)
  return setmetatable({}, {
    __index = function(_, key)
      if overrides[key] ~= nil then return overrides[key] end
      local value = ctx[key]
      if value ~= nil then return value end
      return _G[key]
    end,
  })
end

-- Renderiza `name` dentro de `layout`. layout = false devolve só a página.
function M.page(ctx, name, layout)
  local content = {}
  local self_ref = { content_for = function(_, key) return content[key] or "" end }
  content.inner = load_template(name)(env_for(ctx, { self = self_ref }))
  if layout == false then return content.inner end
  return load_template(layout or "layouts.app")(env_for(ctx, { self = self_ref }))
end

return M
