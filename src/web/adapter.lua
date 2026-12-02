-- Ponte entre os controllers (que recebem um contexto `self` e devolvem uma tabela
-- de resposta) e o Turbo (que chama handlers com a requisição HTTP).
local turbo = require("turbo")
local cjson = require("cjson.safe")
local csrf = require("src.web.csrf")
local render = require("src.web.render")

local M = {}

-- Campos multipart chegam como tabela: o conteúdo fica em [1] e os cabeçalhos em
-- ["content-disposition"]. Só é arquivo quando traz `filename`; o resto é texto.
local function first_value(values)
  local value = values
  if type(values) == "table" then value = values[1] end
  if type(value) ~= "table" then return value end
  local disposition = value["content-disposition"] or {}
  if disposition.filename then
    return { content = value[1], filename = disposition.filename }
  end
  return value[1]
end

local function read_params(handler)
  local params = {}
  local sources = { handler.request.arguments }
  if handler.request.connection then sources[#sources + 1] = handler.request.connection.arguments end
  for _, source in ipairs(sources) do
    for name, values in pairs(source) do
      params[name] = first_value(values)
    end
  end
  return params
end

-- Monta o contexto que os controllers recebem: params (query + form + caminho),
-- cookies lidos da requisição e a lista de cookies a enviar na resposta.
function M.context(handler, captures, names)
  local params = read_params(handler)
  for i, name in ipairs(names) do params[name] = captures[i] end
  local cookies = {}
  cookies[csrf.COOKIE] = handler:get_cookie(csrf.COOKIE)
  return {
    params = params,
    cookies = cookies,
    new_cookies = {},
    method = handler.request.method,
    path = handler.request.path,
  }
end

-- Converte a tabela de resposta do controller em resposta HTTP.
function M.respond(handler, ctx, res)
  for name, value in pairs(ctx.new_cookies) do
    handler:add_header("Set-Cookie", string.format("%s=%s; Path=/; HttpOnly; SameSite=Lax; Max-Age=%d",
      name, value, csrf.COOKIE_MAX_AGE))
  end

  if res.redirect_to then
    handler:redirect(res.redirect_to, false)
    return
  end

  handler:set_status(res.status or 200)
  for name, value in pairs(res.headers or {}) do handler:set_header(name, value) end

  if res.json then
    handler:set_header("Content-Type", "application/json; charset=utf-8")
    handler:write(cjson.encode(res.json))
    return
  end

  if res.render then
    handler:set_header("Content-Type", "text/html; charset=utf-8")
    handler:write(render.page(ctx, res.render, res.layout))
    return
  end

  handler:set_header("Content-Type", res.content_type or "text/plain; charset=utf-8")
  handler:write(res[1] or "")
end

-- Handler genérico do Turbo. O grupo de rotas (métodos e nomes de parâmetros)
-- chega em `options`, definido em src/web/app.lua.
M.Handler = turbo.web.RequestHandler:subclass("TsukiHandler")

function M.Handler:initialize(application, request, url_args, options)
  turbo.web.RequestHandler.initialize(self, application, request, url_args, options)
  self.route_group = options
end

-- Erro ao montar a resposta (ex.: template com falha) vira 500 com mensagem.
-- Sem isto, a exceção sai do handler e o cliente fica sem resposta.
function M.safe_respond(handler, ctx, res)
  local ok, err = xpcall(function() M.respond(handler, ctx, res) end, debug.traceback)
  if ok then return end
  io.stderr:write(tostring(err), "\n")
  handler:set_status(500)
  handler:set_header("Content-Type", "text/plain; charset=utf-8")
  handler:write("Erro interno ao montar a página.")
end

local function dispatch(handler, method, captures)
  local group = handler.route_group
  local fn = group and group.methods[method]
  if not fn then error(turbo.web.HTTPError:new(405)) end
  local ctx = M.context(handler, captures, group.names)
  local ok, res = xpcall(fn, debug.traceback, ctx)
  if not ok then
    io.stderr:write(tostring(res), "\n")
    res = { status = 500, content_type = "text/plain; charset=utf-8", "Erro interno." }
  end
  M.safe_respond(handler, ctx, res)
end

function M.Handler:get(...) dispatch(self, "GET", { ... }) end
function M.Handler:post(...) dispatch(self, "POST", { ... }) end

return M
