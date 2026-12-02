-- Capas de obras pela AniList, com cache em disco.
-- Portado de TsukimiPy-v6 (src/tsukimipy/covers.py).
--
-- A AniList aceita busca direta pelo ID do MAL (`Media(idMal:)`) e pelo ID da
-- própria AniList (`Media(id:)`). Cada obra é consultada no máximo uma vez:
-- a imagem fica em `static/covers/cache/`, "não encontrada" vira `.miss` (30d)
-- e falhas transitórias viram `.err` (10 min).

local cjson = require("cjson.safe")

local shell
local semaphore
if ngx then
  local ok_shell, mod_shell = pcall(require, "resty.shell")
  if ok_shell then shell = mod_shell end
  local ok_sema, mod_sema = pcall(require, "ngx.semaphore")
  if ok_sema then semaphore = mod_sema end
end

local Service = {}

Service.KINDS = { ANIME = true, MANGA = true }

local QUERY_MAL = "query ($id: Int, $type: MediaType) { Media(idMal: $id, type: $type) { coverImage { large } } }"
local QUERY_ANILIST = "query ($id: Int, $type: MediaType) { Media(id: $id, type: $type) { coverImage { large } } }"

local MIN_INTERVAL = tonumber(os.getenv("TSUKIMI_COVER_INTERVAL")) or 2.0
local MISS_TTL = 30 * 24 * 3600
local ERROR_TTL = 600
local MAX_BYTES = 5 * 1024 * 1024
local TIMEOUT = 10
local USER_AGENT = os.getenv("TSUKIMI_USER_AGENT") or "Tsukimi/0.1 (personal catalog; openresty)"

local EXT_ORDER = { ".jpg", ".png", ".webp" }
local EXT_BY_TYPE = {
  ["image/jpeg"] = ".jpg",
  ["image/jpg"] = ".jpg",
  ["image/png"] = ".png",
  ["image/webp"] = ".webp",
}
local MIME_BY_EXT = {
  [".jpg"] = "image/jpeg",
  [".png"] = "image/png",
  [".webp"] = "image/webp",
}

local next_slot = 0
local in_flight = {}
local ensured_dirs = {}
local seq = 0

local function cache_dir()
  local dir = os.getenv("TSUKIMI_COVER_CACHE")
  if dir and dir ~= "" then return dir:gsub("/+$", "") end
  return "static/covers/cache"
end

local function endpoint()
  local url = os.getenv("TSUKIMI_ANILIST_URL")
  if url and url ~= "" then return url end
  return "https://graphql.anilist.co"
end

local function file_exists(path)
  local handle = io.open(path, "rb")
  if not handle then return false end
  handle:close()
  return true
end

local function read_timestamp(path)
  local handle = io.open(path, "r")
  if not handle then return nil end
  local content = handle:read("*a")
  handle:close()
  return tonumber(content)
end

local function write_marker(path)
  local handle = io.open(path, "w")
  if not handle then return end
  handle:write(tostring(os.time()))
  handle:close()
end

local function ensure_dir(dir)
  if ensured_dirs[dir] then return true end
  local ok
  if shell then
    ok = shell.run({ "mkdir", "-p", dir }, nil, 2000, 4096)
  else
    ok = os.execute("mkdir -p " .. string.format("%q", dir)) == 0
  end
  if ok then ensured_dirs[dir] = true end
  return ok
end

local function find_cached(stem)
  for _, ext in ipairs(EXT_ORDER) do
    local path = stem .. ext
    if file_exists(path) then
      return path, MIME_BY_EXT[ext]
    end
  end
  return nil
end

local function marker_fresh(path, ttl)
  local ts = read_timestamp(path)
  if not ts then return false end
  return (os.time() - ts) < ttl
end

local function throttle()
  local now = ngx and ngx.now and ngx.now() or os.time()
  local scheduled = math.max(now, next_slot)
  next_slot = scheduled + MIN_INTERVAL
  local wait = scheduled - now
  if wait > 0 and ngx and ngx.sleep then
    ngx.sleep(wait)
  end
end

local function log_warn(message)
  if ngx and ngx.log then
    ngx.log(ngx.WARN, message)
  end
end

local function run_curl(args, stdin_data, max_size)
  if not shell then
    return nil, "resty.shell indisponível fora do OpenResty"
  end
  local ok, stdout, stderr, reason, status = shell.run(args, stdin_data, (TIMEOUT + 2) * 1000, max_size or (1024 * 1024))
  if not ok then
    return nil, tostring(reason or status or stderr or "falha ao executar curl")
  end
  return stdout or "", nil
end

local function lookup_anilist(kind, media_id, by_anilist)
  local query = by_anilist and QUERY_ANILIST or QUERY_MAL
  local body = cjson.encode({
    query = query,
    variables = { id = media_id, type = kind },
  })

  throttle()

  local stdout, err = run_curl({
    "curl", "-sS", "-L",
    "--max-time", tostring(TIMEOUT),
    "-H", "Content-Type: application/json",
    "-H", "Accept: application/json",
    "-A", USER_AGENT,
    "-w", "\n%{http_code}",
    "--data-binary", "@-",
    endpoint(),
  }, body, 1024 * 1024)

  if not stdout then
    return nil, true, "falha de rede: " .. tostring(err)
  end

  local raw_body, code_str = stdout:match("^(.*)\n(%d%d%d)%s*$")
  local code = tonumber(code_str)
  if not code then
    return nil, true, "resposta inválida ao consultar AniList"
  end
  if code == 404 then
    return nil, false
  end
  if code ~= 200 then
    return nil, true, "AniList respondeu HTTP " .. tostring(code)
  end

  local payload = cjson.decode(raw_body or "")
  if type(payload) ~= "table" then
    return nil, true, "JSON inválido da AniList"
  end

  if type(payload.errors) == "table" and not (type(payload.data) == "table" and type(payload.data.Media) == "table") then
    for _, item in ipairs(payload.errors) do
      local status = type(item) == "table" and tonumber(item.status)
      if status == 404 then return nil, false end
      if status == 429 or (status and status >= 500) then
        return nil, true, "AniList retornou erro " .. tostring(status)
      end
    end
    return nil, false
  end

  local media = type(payload.data) == "table" and payload.data.Media
  if type(media) ~= "table" then
    return nil, false
  end
  local cover = media.coverImage
  local url = type(cover) == "table" and cover.large
  if type(url) ~= "string" or not url:match("^https?://") then
    return nil, false
  end
  return url, false
end

local function download_image(url, tmp_path)
  local stdout, err = run_curl({
    "curl", "-sS", "-L",
    "--max-time", tostring(TIMEOUT),
    "--max-filesize", tostring(MAX_BYTES),
    "-H", "Accept: image/*",
    "-A", USER_AGENT,
    "-o", tmp_path,
    "-w", "%{http_code}\n%{content_type}\n%{size_download}",
    url,
  }, nil, 64 * 1024)

  if not stdout then
    os.remove(tmp_path)
    return nil, true, tostring(err)
  end

  local code_str, raw_ctype, size_str = stdout:match("^(%d%d%d)\n([^\n]*)\n(%d+)%s*$")
  local code = tonumber(code_str)
  local size = tonumber(size_str) or 0
  if not code then
    os.remove(tmp_path)
    return nil, true, "resposta inválida ao baixar capa"
  end
  if code == 404 then
    os.remove(tmp_path)
    return nil, false
  end
  if code ~= 200 then
    os.remove(tmp_path)
    return nil, true, "CDN respondeu HTTP " .. tostring(code)
  end

  local ctype = (raw_ctype or ""):match("^[^;]*"):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local ext = EXT_BY_TYPE[ctype]
  if not ext or size <= 0 or size > MAX_BYTES then
    os.remove(tmp_path)
    return nil, false
  end

  return ext, false
end

local function fetch_cover(kind, media_id, by_anilist)
  local dir = cache_dir()
  local prefix = by_anilist and ("anilist-" .. kind:lower()) or kind:lower()
  local stem = dir .. "/" .. prefix .. "-" .. tostring(media_id)

  local cached_path, cached_mime = find_cached(stem)
  if cached_path then return cached_path, cached_mime end

  local miss_path = stem .. ".miss"
  if marker_fresh(miss_path, MISS_TTL) then return nil end

  local err_path = stem .. ".err"
  if marker_fresh(err_path, ERROR_TTL) then return nil end

  if ngx and semaphore then
    local existing = in_flight[stem]
    if existing then
      existing.waiters = existing.waiters + 1
      existing.sem:wait(30)
      return find_cached(stem)
    end
    local sem = semaphore.new(0)
    if sem then
      in_flight[stem] = { sem = sem, waiters = 0 }
    end
  end

  local result_path, result_mime
  local ok, run_err = pcall(function()
    local cached_again, mime_again = find_cached(stem)
    if cached_again then
      result_path, result_mime = cached_again, mime_again
      return
    end

    local url, transient, err_msg = lookup_anilist(kind, media_id, by_anilist)
    if transient then
      log_warn(string.format("capa %s %d não baixada agora: %s (nova tentativa em 10 min)", prefix, media_id, tostring(err_msg)))
      ensure_dir(dir)
      write_marker(err_path)
      return
    end
    if not url then
      ensure_dir(dir)
      write_marker(miss_path)
      return
    end

    ensure_dir(dir)
    seq = seq + 1
    local pid = (ngx and ngx.worker and ngx.worker.pid and ngx.worker.pid()) or 0
    local tmp_path = string.format("%s/.part-%d-%d", dir, pid, seq)

    local ext, dl_transient, dl_err = download_image(url, tmp_path)
    if dl_transient then
      log_warn(string.format("capa %s %d não baixada agora: %s (nova tentativa em 10 min)", prefix, media_id, tostring(dl_err)))
      write_marker(err_path)
      return
    end
    if not ext then
      write_marker(miss_path)
      return
    end

    local target = stem .. ext
    local renamed, rename_err = os.rename(tmp_path, target)
    if not renamed then
      os.remove(tmp_path)
      log_warn("falha ao salvar capa em " .. target .. ": " .. tostring(rename_err))
      write_marker(err_path)
      return
    end

    os.remove(miss_path)
    os.remove(err_path)
    result_path, result_mime = target, MIME_BY_EXT[ext]
  end)

  local entry = in_flight[stem]
  if entry then
    in_flight[stem] = nil
    if entry.waiters > 0 then
      entry.sem:post(entry.waiters)
    end
  end

  if not ok then
    log_warn("erro inesperado ao buscar capa: " .. tostring(run_err))
    return nil
  end
  return result_path, result_mime
end

local function parse_positive_int(value)
  local num = tonumber(value)
  if not num or num <= 0 or num ~= math.floor(num) then return nil end
  return num
end

function Service.get_cover(media_type, mal_id)
  local kind = type(media_type) == "string" and media_type:upper() or ""
  local id = parse_positive_int(mal_id)
  if not Service.KINDS[kind] or not id then return nil end
  return fetch_cover(kind, id, false)
end

function Service.get_cover_by_anilist(media_type, anilist_id)
  local kind = type(media_type) == "string" and media_type:upper() or ""
  local id = parse_positive_int(anilist_id)
  if not Service.KINDS[kind] or not id then return nil end
  return fetch_cover(kind, id, true)
end

function Service.cover_url(item)
  if type(item) ~= "table" then return nil end
  if type(item.cover_path) == "string" and item.cover_path ~= "" then
    return item.cover_path
  end
  local kind = type(item.media_type) == "string" and Service.KINDS[item.media_type] and item.media_type:lower()
  if not kind then return nil end
  local mal_id = parse_positive_int(item.external_mal)
  if mal_id then
    return "/covers/" .. kind .. "/" .. tostring(mal_id)
  end
  local anilist_id = parse_positive_int(item.external_anilist)
  if anilist_id then
    return "/covers/anilist/" .. kind .. "/" .. tostring(anilist_id)
  end
  return nil
end

return Service
