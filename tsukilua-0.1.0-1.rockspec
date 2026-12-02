-- Fonte única de dependências do TsukiLua. Use ./setup.sh para instalar tudo.
--
-- O Turbo NÃO está aqui de propósito: o Makefile dele grava sempre em /usr/local
-- (ignora --tree e PREFIX), então não dá para instalá-lo no lua_modules do projeto.
-- Ele é instalado uma vez no sistema:  sudo luarocks --lua-version=5.1 install turbo
rockspec_format = "3.0"
package = "tsukilua"
version = "0.1.0-1"

source = {
  url = "git+https://github.com/biscoito/tsukilua.git",
}

description = {
  summary = "Catálogo pessoal de animes, mangás, jogos e filmes, em Lua.",
  license = "MIT",
}

dependencies = {
  "lua >= 5.1",
  "etlua >= 1.3",       -- templates
  "lsqlite3 >= 0.9",    -- driver SQLite (módulo C)
  "lua-cjson >= 2.1",   -- JSON (módulo C)
  "luasocket >= 3.0",   -- relógio e pausa para o limite da AniList
}

test_dependencies = {
  "busted >= 2.2",
}

build = {
  type = "none",
}
