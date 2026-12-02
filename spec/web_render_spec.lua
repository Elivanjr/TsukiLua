-- D5: valores escapados duas vezes. Templates chamam escape(...) dentro de <%= %>,
-- e <%= %> escapa de novo. Título com "&" tem de aparecer escapado uma única vez.
local H = require("spec.helper")
local service = require("src.application.library")
local Media = require("src.domain.media")
local media = require("src.web.controllers.media_controller")
local render = require("src.web.render")

describe("D5: escape simples nos templates", function()
  before_each(function() H.reset() end)

  it("título com & aparece como &amp; (uma vez)", function()
    local _, v = Media.validate({ title = "Tom & Jerry", media_type = "ANIME", progress_unit = "EPISODE", library_status = "PLANNED", priority = "NORMAL" })
    service.create(v)
    local ctx = H.bare_request({})
    media.library(ctx)
    local html = render.page(ctx, "pages.library", "layouts.app")
    assert.truthy(html:find("Tom &amp; Jerry", 1, true), "título deveria aparecer escapado uma vez")
    assert.is_nil(html:find("&amp;amp;", 1, true), "escape duplo encontrado")
  end)
end)

-- D7: paginação quebrava ao renderizar. O template chama page_url(n) sem dois-pontos,
-- mas o helper esperava o widget como primeiro argumento, então `page` ficava nil.
describe("D7: paginação da biblioteca renderiza", function()
  before_each(function() H.reset() end)

  it("página com mais de uma página mostra o link da próxima página", function()
    for i = 1, 30 do
      local _, v = Media.validate({ title = "Obra " .. i, media_type = "ANIME", progress_unit = "EPISODE", library_status = "PLANNED", priority = "NORMAL" })
      service.create(v)
    end
    local ctx = H.bare_request({ page = "1" })
    media.library(ctx)
    local ok, html = pcall(render.page, ctx, "pages.library", "layouts.app")
    assert.is_true(ok, tostring(html))
    assert.truthy(html:find('href="/library?page=2"', 1, true))
  end)
end)
