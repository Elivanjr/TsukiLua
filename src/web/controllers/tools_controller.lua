local csrf = require("src.web.csrf")
local cjson = require("cjson.safe")
local backup = require("src.application.backup")
local imports = require("src.application.imports")

local Controller = {}

local function render_xml_form(self)
  self.page_title = "Importar XML do MAL"
  self.nav_page = "settings"
  self.csrf_token = csrf.generate_token(self)
  return { render = "pages.import-mal", layout = "layouts.app" }
end

local function reject(self)
  if csrf.validate_token(self) then return nil end
  return { status = 403, content_type = "text/plain; charset=utf-8", "Token de formulário inválido." }
end

function Controller.export(self)
  return { json = backup.export(), headers = { ["Content-Disposition"] = "attachment; filename=tsukilua-backup.json" } }
end

function Controller.import(self)
  local rejected = reject(self)
  if rejected then return rejected end
  local ok, message = backup.import(self.params.backup)
  if not ok then return { status = 400, content_type = "text/plain", message } end
  return { redirect_to = "/library" }
end

-- Importa o JSON salvo da API pública do Jikan/MAL. Assim a aplicação continua
-- local: o usuário baixa o JSON no navegador e o envia para este endpoint.
function Controller.import_mal(self)
  local rejected = reject(self)
  if rejected then return rejected end
  local payload = cjson.decode(self.params.mal_json or "")
  local id, failure = imports.import_mal_json(payload and (payload.data or payload))
  if not id then
    if type(failure) == "table" then return { status = 400, json = { errors = failure } } end
    return { status = 400, content_type = "text/plain", failure }
  end
  return { redirect_to = "/library/" .. tostring(id) }
end

function Controller.mal_xml_form(self)
  return render_xml_form(self)
end

function Controller.import_mal_xml(self)
  local rejected = reject(self)
  if rejected then return rejected end
  local per_file_limit = tonumber(self.params.limit)
  if per_file_limit and (per_file_limit < 1 or per_file_limit > 2000) then per_file_limit = nil end
  local entries, read_error = imports.read_mal_xml(self.params, per_file_limit)
  if not entries then self.import_error = read_error; return render_xml_form(self) end
  local result, import_error = imports.import_mal_xml(entries)
  if not result then self.import_error = "A importação falhou: " .. tostring(import_error); return render_xml_form(self) end
  self.import_result = result
  return render_xml_form(self)
end

return Controller
