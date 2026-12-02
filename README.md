# Tsukimi (月見)

Catálogo pessoal local de mídias. Uma instalação, um usuário, dados no próprio computador.

Stack: Lua (LuaJIT), Turbo (servidor HTTP), Etlua (templates), SQLite (`lsqlite3`). Dependências gerenciadas pelo Lux (`lx`). Sem OpenResty.

## Preparação

Dependências Lua (árvore LuaJIT):

    lx --lua-version jit sync

O banco SQLite é criado localmente em `data/tsukimi.db` (ou no caminho definido em `TSUKIMI_DB_PATH`). 
## Uso

Subir o servidor (aplica as migrations antes, de forma idempotente):

    ./server.sh

Caminhos podem ser ajustados por variável de ambiente: `LUAJIT_BIN`, `TSUKIMI_PORT`, `TSUKIMI_BIND`, `TSUKIMI_DB_PATH`. Com o servidor no ar, acesse `http://localhost:8080/` (redireciona para `/library`); `/health` responde sem consultar o banco.

Para parar o servidor:

    kill "$(cat logs/tsukimi.pid)"

Testes:

    spec/run.sh     unitários e de caracterização (banco temporário, nada do uso real)
                    precisa do busted: luarocks install busted
    spec/e2e.sh    ponta a ponta: sobe o servidor e percorre o fluxo com curl

## Estrutura

Dependências de camada: `web → application → domain`; `infra` implementa o que `application` usa. `domain` não depende de nada do projeto.

    main.lua                      ponto de entrada: sobe o Turbo
    lux.toml                      dependências Lua
    server.sh                     aplica migrations e sobe main.lua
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
        app.lua                   tabela de rotas e handler do Turbo
        adapter.lua               converte contexto e resposta entre controllers e Turbo
        csrf.lua                  token CSRF por dupla submissão
        render.lua                templates Etlua e layout
        controllers/              recebem requisições e chamam application
        page.lua                  contexto comum das páginas
        covers.lua                URL pública das capas
        html.lua                  escape e url_encode
    views/                        templates Etlua
    static/                       CSS, JS e assets locais
    spec/                         suíte de caracterização, regressões e e2e
    data/                         banco SQLite local
