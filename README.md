# Tsukimi (月見)

Catálogo pessoal local de mídias. Uma instalação, um usuário, dados no próprio computador.

Stack: Lua, LuaJIT, Lapis, OpenResty, Etlua, SQLite (`lsqlite3`). Dependências gerenciadas pelo Lux (`lx`).

## Preparação

Dependências Lua (árvore LuaJIT):

    lx --lua-version jit sync

O banco SQLite é criado localmente em `data/tsukimi.db` (ou no caminho definido em `TSUKIMI_DB_PATH`). O `server.sh` cria também `~/.config/tsukimi/app.secret`, usado para assinar tokens CSRF, com permissão privada.

## Uso

Subir o servidor (aplica as migrations antes, de forma idempotente):

    ./server.sh

Caminhos podem ser ajustados por variável de ambiente: `OPENRESTY`, `OPENRESTY_LUALIB`, `LUAJIT_BIN`, `TSUKIMI_PORT`, `TSUKIMI_DB_PATH`, `TSUKIMI_SECRET_FILE`. Com o servidor no ar, acesse `http://localhost:8080/` (redireciona para `/library`); `/health` responde sem consultar o banco.

Para parar o servidor:

    kill "$(cat logs/nginx.pid)"

Testes de caracterização (banco e segredo temporários, nada do uso real):

    spec/run.sh

## Estrutura

Dependências de camada: `web → application → domain`; `infra` implementa o que `application` usa. `domain` não depende de nada do projeto.

    app.lua                       composição: rotas Lapis
    config.lua                    configuração do Lapis
    lux.toml                      dependências Lua
    server.sh                     sobe o OpenResty
    db_migrate.sh                 aplica migrations SQLite
    database/migrations/          migrations numeradas, em SQL puro
    database/local_secret.lua     leitura do segredo local de sessão
    src/
      domain/                     regras puras: validação de obra e catálogo de códigos
      application/                casos de uso: biblioteca, ciclos, importações, backup, tags, estatísticas
      infra/
        db/                       driver SQLite (lsqlite3) e repositórios (só SQL)
        covers.lua                busca e cache de capas (AniList)
        mal_xml.lua               parser XML do MyAnimeList
      web/
        controllers/              recebem requisições e chamam application
        page.lua                  contexto comum das páginas
        covers.lua                URL pública das capas
        html.lua                  escape e url_encode
    views/                        templates Etlua
    static/                       CSS, JS e assets locais
    spec/                         suíte de caracterização e testes de regressão
    data/                         banco SQLite local
