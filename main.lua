-- Ponto de entrada: sobe o Tsukimi com Turbo (sem OpenResty).
-- Rode a partir da raiz do projeto: luajit main.lua
local turbo = require("turbo")
local app = require("src.web.app").build()

local port = tonumber(os.getenv("TSUKIMI_PORT")) or 8080
local address = os.getenv("TSUKIMI_BIND") or "127.0.0.1"

app:listen(port, address)
io.stdout:write(string.format("Tsukimi em http://%s:%d\n", address, port))
io.stdout:flush()
turbo.ioloop.instance():start()
