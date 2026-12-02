# Tsukimi (月見)

Catálogo pessoal local de mídias. Uma instalação, um usuário, dados no próprio computador.

Stack: Lua, LuaJIT, Lapis, OpenResty, Etlua, SQLite (`lsqlite3`). Dependências gerenciadas pelo Lux (`lx`).

## Preparação

Dependências Lua (árvore LuaJIT):

    lx --lua-version jit sync

O banco SQLite é criado localmente em `data/tsukimi.db` (ou no caminho definido em `TSUKIMI_DB_PATH`). O `server.sh` cria também `~/.config/tsukimi/app.secret`, usado para assinar tokens CSRF, com permissão privada.

## Uso

Aplicar migrations (sem repetir as já aplicadas):

    ./db_migrate.sh

Servidor:

    ./server.sh

Com o servidor no ar, acesse `http://localhost:8080/` (redireciona para `/library`); `/health` responde sem consultar o banco.

Para parar o servidor:

    kill "$(cat logs/nginx.pid)"

## Estrutura

    app.lua                  aplicação Lapis e rotas
    config.lua               configuração do Lapis (porta, modo de desenvolvimento)
    lux.toml                 dependências Lua
    server.sh                gera nginx.conf e sobe o servidor
    db_migrate.sh            aplica as migrations do SQLite
    database/
      sqlite.lua             driver SQLite (lsqlite3)
      local_secret.lua       leitura do segredo local de sessão
      migrations/            migrations numeradas, em SQL puro
    src/
      controllers/           recebem requisições e delegam às regras
      importers/             importação de listas XML do MyAnimeList
      models/                conceitos e validações do domínio
      services/              consultas SQL e regras da aplicação
      util/                  helpers HTML/URL
    views/                   templates Etlua
    static/                  CSS, JS e assets locais
    data/                    banco SQLite local
