-- CSRF por dupla submissão. Um token aleatório vai num cookie HttpOnly (SameSite=Lax)
-- e o mesmo valor vai num campo oculto do formulário. Um POST só passa se os dois
-- forem iguais: sites externos não leem o cookie nem o formulário.
local M = {}

M.COOKIE = "tsukilua_token"
M.COOKIE_MAX_AGE = 30 * 24 * 3600

-- 32 bytes aleatórios do sistema, em hexadecimal. Sem dependência C.
local function new_key()
  local file = assert(io.open("/dev/urandom", "rb"))
  local bytes = file:read(32)
  file:close()
  return (bytes:gsub(".", function(c) return string.format("%02x", c:byte()) end))
end

-- Devolve o token da sessão, criando um se o cliente ainda não tiver.
function M.generate_token(self)
  self.cookies = self.cookies or {}
  local key = self.cookies[M.COOKIE]
  if not key then
    key = new_key()
    self.cookies[M.COOKIE] = key
    self.new_cookies = self.new_cookies or {}
    self.new_cookies[M.COOKIE] = key
  end
  return key
end

-- true quando o formulário trouxe o mesmo token que o cookie.
function M.validate_token(self)
  local token = self.params and self.params.csrf_token
  local key = self.cookies and self.cookies[M.COOKIE]
  if type(token) ~= "string" or type(key) ~= "string" or key == "" then return nil end
  if #token ~= #key then return nil end
  local diff = 0
  for i = 1, #key do
    diff = diff + math.abs(token:byte(i) - key:byte(i))
  end
  if diff == 0 then return true end
  return nil
end

return M
