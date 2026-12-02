-- D9: parâmetros com underscore (:media_type, :anilist_id) não casavam na compilação
-- de rotas, e o padrão virava "([^/]+)_type". As rotas de capa nunca casaram.
local app = require("src.web.app").build()

local function find_route(path)
  for _, handler in ipairs(app.handlers) do
    local captures = { path:match(handler[1]) }
    if #captures > 0 then return handler, captures end
  end
end

describe("rotas com parâmetros", function()
  it("/covers/:media_type/:mal_id casa e nomeia os parâmetros", function()
    local handler, captures = find_route("/covers/anime/42")
    assert.is_truthy(handler)
    assert.same({ "anime", "42" }, captures)
    assert.same({ "media_type", "mal_id" }, handler[3].names)
  end)

  it("/covers/anilist/:media_type/:anilist_id casa e nomeia os parâmetros", function()
    local handler, captures = find_route("/covers/anilist/manga/7")
    assert.is_truthy(handler)
    assert.same({ "manga", "7" }, captures)
    assert.same({ "media_type", "anilist_id" }, handler[3].names)
  end)
end)
