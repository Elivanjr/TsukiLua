-- Regra de dependência (seção 5 do plano): web → application → domain, infra implementa.
-- domain não conhece nada do projeto nem do mundo externo; application não fala
-- com o driver nem com lapis/ngx diretamente; web não acessa infra de banco.
local function files_in(dir)
  local p = io.popen('find ' .. dir .. ' -name "*.lua"')
  local out = {}
  for line in p:lines() do out[#out + 1] = line end
  p:close()
  return out
end

local function requires_of(path)
  local f = assert(io.open(path, "r"))
  local text = f:read("*a")
  f:close()
  local found = {}
  for module in text:gmatch('require%s*%(?%s*"([^"]+)"') do found[#found + 1] = module end
  return found
end

local RULES = {
  { from = "src/domain", forbid = { "^src%.application", "^src%.infra", "^src%.web", "^database", "^lapis", "^ngx", "^cjson", "^lsqlite3" } },
  { from = "src/application", forbid = { "^src%.web", "^database", "^src%.infra%.db%.sqlite", "^lapis", "^lsqlite3" } },
  { from = "src/web", forbid = { "^src%.infra%.db", "^database", "^lsqlite3" } },
}

local function violations(rule, file_list)
  local bad = {}
  for _, path in ipairs(file_list) do
    for _, module in ipairs(requires_of(path)) do
      for _, pattern in ipairs(rule.forbid) do
        if module:find(pattern) then bad[#bad + 1] = path .. " -> " .. module end
      end
    end
  end
  return bad
end

describe("regras de camada", function()
  for _, rule in ipairs(RULES) do
    it(rule.from .. " respeita a regra de dependência", function()
      local bad = violations(rule, files_in(rule.from))
      assert.same({}, bad)
    end)
  end

  -- Prova de não-vacuidade: a checagem precisa acusar uma violação conhecida.
  it("detecta uma violação injetada (não-vacuidade)", function()
    local fake = { "src/domain/injected.lua" }
    local f = assert(io.open(fake[1], "w"))
    f:write('local repo = require("src.infra.db.media_repo")\n')
    f:close()
    local bad = violations(RULES[1], fake)
    os.remove(fake[1])
    assert.equals(1, #bad)
  end)
end)
