FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive \
    TSUKILUA_BIND=0.0.0.0 \
    TSUKILUA_PORT=8080 \
    TSUKILUA_DB_PATH=/app/data/tsukilua.db

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       ca-certificates curl gcc make unzip python3 \
       luajit luarocks sqlite3 libsqlite3-dev libssl-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY tsukilua-0.1.0-1.rockspec ./
COPY scripts/install-turbo.sh ./scripts/install-turbo.sh
COPY docker/covers_offline.lua ./docker/covers_offline.lua

RUN LUA_INCDIR=/usr/include/luajit-2.1 \
    luarocks --lua-version=5.1 --tree=/app/lua_modules \
    install --only-deps tsukilua-0.1.0-1.rockspec \
    && ./scripts/install-turbo.sh

COPY . .

# A imagem publicada não contém nem executa integrações com APIs externas.
COPY docker/covers_offline.lua ./src/infra/covers.lua

RUN mkdir -p /app/data /app/static/covers/cache \
    && chmod +x /app/iniciaTsukiLua.sh

EXPOSE 8080

CMD ["sh", "-c", "eval \"$(luarocks --lua-version=5.1 --tree=/app/lua_modules path)\" && ./iniciaTsukiLua.sh --migrate && exec luajit main.lua"]
