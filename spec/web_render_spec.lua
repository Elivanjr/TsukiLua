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

-- D10: cover_url no contexto era definido como function(_, item) (convenção de widget),
-- mas os templates chamam cover_url(item) sem dois-pontos. Resultado: nil em toda obra,
-- e os cards nunca recebiam a URL da capa.
describe("D10: templates recebem a URL da capa", function()
  before_each(function() H.reset() end)

  it("página de detalhe de obra com ID MAL gera a URL da capa", function()
    local _, v = Media.validate({ title = "Com capa", media_type = "MANGA", progress_unit = "CHAPTER", library_status = "PLANNED", priority = "NORMAL", external_mal = "126146" })
    local id = service.create(v)
    local ctx = H.bare_request({ id = tostring(id) })
    media.show(ctx)
    local html = render.page(ctx, "pages.media-details", "layouts.app")
    assert.truthy(html:find("covers/manga/126146", 1, true), "URL da capa ausente no detalhe")
    assert.truthy(html:find("background-image", 1, true), "background-image ausente no detalhe")
  end)
end)

-- Ícones: a navegação usa PNGs de static/icons, não emojis.
describe("ícones de navegação", function()
  before_each(function() H.reset() end)

  it("layout traz os cinco ícones PNG e nenhum emoji de navegação", function()
    local ctx = H.bare_request({})
    media.library(ctx)
    local html = render.page(ctx, "pages.library", "layouts.app")
    for _, nome in ipairs({ "dashboard", "biblioteca", "estatisticas", "tags", "configuracoes" }) do
      assert.truthy(html:find('src="/static/icons/' .. nome .. '.png"', 1, true), "ícone ausente: " .. nome)
    end
    for _, emoji in ipairs({ "⌂", "📖", "📊", "🏷", "⚙" }) do
      assert.is_nil(html:find(emoji, 1, true), "emoji ainda presente: " .. emoji)
    end
  end)
end)
