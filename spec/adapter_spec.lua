-- D8: erro ao montar a resposta precisa virar 500, não derrubar o handler.
local adapter = require("src.web.adapter")

local function fake_handler()
  local h = { status = nil, body = nil, headers = {} }
  function h:set_status(code) self.status = code end
  function h:set_header(name, value) self.headers[name] = value end
  function h:add_header(name, value) self.headers[name] = value end
  function h:redirect(url) self.redirected = url end
  function h:write(text) self.body = text end
  return h
end

describe("adapter.safe_respond", function()
  it("template inexistente vira 500 com mensagem", function()
    local h = fake_handler()
    local ctx = { new_cookies = {} }
    adapter.safe_respond(h, ctx, { render = "pages.nao_existe", layout = false })
    assert.equals(500, h.status)
    assert.equals("Erro interno ao montar a página.", h.body)
  end)

  it("resposta normal não é alterada", function()
    local h = fake_handler()
    adapter.safe_respond(h, { new_cookies = {} }, { status = 201, content_type = "text/plain", "ok" })
    assert.equals(201, h.status)
    assert.equals("ok", h.body)
  end)
end)
