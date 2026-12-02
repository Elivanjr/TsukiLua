local path = os.getenv("TSUKIMI_SECRET_FILE")
if not path or path == "" then
  path = (os.getenv("HOME") or ".") .. "/.config/tsukimi/app.secret"
end

local file, err = io.open(path, "r")
assert(file, "Segredo local ausente em " .. path .. ". Execute ./server.sh para gerar um arquivo local seguro.")
local secret = file:read("*l")
file:close()
assert(secret and #secret >= 32, "Segredo local inválido em " .. path .. ".")
return secret
