local H = require("spec.helper")
local mal = require("src.importers.mal_xml")

describe("importers.mal_xml", function()
  it("lê anime com status e entidades XML", function()
    local xml = [==[<?xml version="1.0"?><myanimelist><anime><series_title>Tom &amp; Jerry &#65;</series_title><series_animedb_id>5</series_animedb_id></anime></myanimelist>]==]
    local items = mal.parse(xml, 2000)
    assert.equals(1, #items)
    assert.equals("ANIME", items[1].kind)
    assert.equals("Tom & Jerry A", items[1].fields.series_title)
  end)

  it("lê mangá e CDATA", function()
    local xml = [==[<myanimelist><manga><manga_title><![CDATA[<Berserk>]]></manga_title></manga></myanimelist>]==]
    local items = mal.parse(xml, 2000)
    assert.equals("MANGA", items[1].kind)
    assert.equals("<Berserk>", items[1].fields.manga_title)
  end)

  it("remove BOM UTF-8", function()
    local xml = "\239\187\191<myanimelist><anime><series_title>X</series_title></anime></myanimelist>"
    assert.equals(1, #mal.parse(xml, 2000))
  end)

  it("recusa DTD e entidades externas", function()
    local items, msg = mal.parse([==[<!DOCTYPE x [<!ENTITY a SYSTEM "file:///etc/passwd">]><myanimelist/>]==], 2000)
    assert.is_nil(items)
    assert.equals("DTD e entidades externas não são aceitos.", msg)
  end)

  it("recusa XML sem itens reconhecíveis", function()
    local items, msg = mal.parse("<myanimelist></myanimelist>", 2000)
    assert.is_nil(items)
    assert.equals("O XML não contém itens anime ou mangá reconhecíveis.", msg)
  end)

  it("respeita o limite de itens", function()
    local items, msg = mal.parse("<m><anime><series_title>a</series_title></anime><anime><series_title>b</series_title></anime></m>", 1)
    assert.is_nil(items)
    assert.equals("O arquivo excede o limite de itens permitido.", msg)
  end)

  it("recusa não-texto", function()
    local _, msg = mal.parse(nil, 10)
    assert.equals("O conteúdo do XML não chegou como texto.", msg)
  end)
end)
