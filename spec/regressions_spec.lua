-- Testes de regressão dos defeitos D1, D2 e D3 (ticket T1).
-- Cada um falhava antes da correção; agora trava o caminho corrigido.
local H = require("spec.helper")
local db = require("src.infra.db.sqlite")
local service = require("src.application.library")
local cycles = require("src.application.cycles")
local tools = require("src.web.controllers.tools_controller")
local cjson = require("cjson.safe")

-- Lê o valor bruto do banco: service.find converte nil em "" por contrato.
local function raw(column)
  return db.query("SELECT " .. column .. " FROM media ORDER BY id DESC LIMIT 1")[1][column]
end

local function mal_entry(id, extra)
  local lines = { "<anime><series_animedb_id>" .. id .. "</series_animedb_id><series_title>Obra " .. id .. "</series_title>" }
  for name, value in pairs(extra or {}) do lines[#lines + 1] = "<" .. name .. ">" .. value .. "</" .. name .. ">" end
  lines[#lines + 1] = "<my_status>Completed</my_status></anime>"
  return table.concat(lines)
end

describe("D1: zero é 'desconhecido' na importação, não valor real", function()
  before_each(function() H.reset() end)

  it("XML: my_score 0 e series_episodes 0 viram nil", function()
    local xml = "<myanimelist>" .. mal_entry(7, { my_score = "0", series_episodes = "0" }) .. "</myanimelist>"
    tools.import_mal_xml(H.request({ anime_xml = { content = xml } }))
    assert.is_nil(raw("score"))
    assert.is_nil(raw("total_units"))
  end)

  it("XML: valores diferentes de zero são preservados", function()
    local xml = "<myanimelist>" .. mal_entry(8, { my_score = "9", series_episodes = "24" }) .. "</myanimelist>"
    tools.import_mal_xml(H.request({ anime_xml = { content = xml } }))
    assert.equals(9, raw("score"))
    assert.equals(24, raw("total_units"))
  end)

  it("JSON Jikan: episodes 0 vira total desconhecido", function()
    local json = cjson.encode({ data = { mal_id = 9, title = "Em exibição", episodes = 0, score = 0 } })
    tools.import_mal(H.request({ mal_json = json }))
    assert.is_nil(raw("total_units"))
    assert.is_nil(raw("score"))
  end)
end)

describe("D4: episódios numéricos do JSON do MAL chegam ao banco", function()
  before_each(function() H.reset() end)

  it("episodes 12 vira total_units 12", function()
    tools.import_mal(H.request({ mal_json = cjson.encode({ data = { mal_id = 9, title = "T", episodes = 12 } }) }))
    assert.equals(12, raw("total_units"))
  end)
end)

describe("D2: conteúdo do upload não vai para o log", function()
  before_each(function() H.reset() end)

  it("importação XML não registra conteúdo do arquivo no ngx.log", function()
    local logged = {}
    local previous = rawget(_G, "ngx")
    _G.ngx = {
      WARN = 5,
      log = function(_, ...)
        local parts = {}
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
        logged[#logged + 1] = table.concat(parts)
      end,
    }
    local secret_marker = "CONTEUDO-PESSOAL-XYZ"
    local xml = "<myanimelist>" .. mal_entry(3, { synopsis = secret_marker }) .. "</myanimelist>"
    local ok, err = pcall(tools.import_mal_xml, H.request({ anime_xml = { content = xml } }))
    _G.ngx = previous
    assert.is_true(ok, tostring(err))
    for _, line in ipairs(logged) do
      assert.is_nil(line:find(secret_marker, 1, true))
    end
  end)
end)

describe("D3: status de ciclo inválido tem erro claro", function()
  before_each(function() H.reset() end)

  it("PLANNED não é status de ciclo e é recusado antes do banco", function()
    local media_id = service.create({ title = "X", media_type = "ANIME", subtype = nil, progress_unit = "EPISODE", library_status = "PLANNED", priority = "NORMAL" })
    local ok, err = pcall(cycles.start, media_id, "PLANNED", 0)
    assert.is_false(ok)
    assert.truthy(tostring(err):find("Status de ciclo inválido.", 1, true))
    assert.equals(0, #db.query("SELECT id FROM consumption_cycle"))
  end)
end)

describe("D6: importação de 'Plan to Watch' com progresso ou datas não cria ciclo PLANNED", function()
  before_each(function() H.reset() end)

  it("entrada planejada com episódios assistidos e data importa sem erro de CHECK", function()
    local xml = [==[<myanimelist><anime><series_animedb_id>21</series_animedb_id><series_title>Planejada</series_title><my_status>Plan to Watch</my_status><my_watched_episodes>3</my_watched_episodes><my_start_date>2021-03-04</my_start_date></anime></myanimelist>]==]
    local self = H.request({ anime_xml = { content = xml } })
    tools.import_mal_xml(self)
    assert.is_nil(self.import_error, tostring(self.import_error))
    assert.equals(1, self.import_result.imported)
    assert.equals("PLANNED", raw("library_status"))
    assert.equals(0, #db.query("SELECT id FROM consumption_cycle"))
  end)
end)
