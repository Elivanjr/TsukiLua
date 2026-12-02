local Media = {}

Media.types = {
  ANIME = "Anime", MANGA = "Mangá", GAME = "Jogo",
  MOVIE = "Filme", SERIES = "Série", BOOK = "Livro",
}
Media.type_options = {
  { code = "ANIME", label = "Anime" }, { code = "MANGA", label = "Mangá" },
  { code = "GAME", label = "Jogo" }, { code = "MOVIE", label = "Filme" },
  { code = "SERIES", label = "Série" }, { code = "BOOK", label = "Livro" },
}
Media.units = {
  EPISODE = "Episódios", CHAPTER = "Capítulos", HOUR = "Horas",
  ROUTE = "Rotas", FILM = "Filmes",
}
Media.unit_options = {
  { code = "EPISODE", label = "Episódios" }, { code = "CHAPTER", label = "Capítulos" },
  { code = "HOUR", label = "Horas" }, { code = "ROUTE", label = "Rotas" },
  { code = "FILM", label = "Filmes" },
}
Media.statuses = {
  PLANNED = "Planejado", IN_PROGRESS = "Em andamento",
  ON_HOLD = "Pausado", DROPPED = "Abandonado", COMPLETED = "Concluído",
}
Media.status_options = {
  { code = "PLANNED", label = "Planejado" }, { code = "IN_PROGRESS", label = "Em andamento" },
  { code = "ON_HOLD", label = "Pausado" }, { code = "DROPPED", label = "Abandonado" },
  { code = "COMPLETED", label = "Concluído" },
}
Media.priorities = { LOW = "Baixa", NORMAL = "Normal", HIGH = "Alta" }
Media.priority_options = {
  { code = "LOW", label = "Baixa" }, { code = "NORMAL", label = "Normal" }, { code = "HIGH", label = "Alta" },
}
Media.subtypes = {
  ANIME = {}, MANGA = { WEBTOON = "Webtoon", CHINESE_MANGA = "Mangá chinês" },
  GAME = { VISUAL_NOVEL = "Visual novel" },
  MOVIE = {}, SERIES = { MINISERIES = "Minissérie" },
  BOOK = { LIGHT_NOVEL = "Light novel" },
}

local function trim(value)
  return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function field(params, name, default)
  local value = params[name]
  if type(value) == "string" then return value end
  return default or ""
end

local function character_count(value)
  return #value:gsub("[\128-\191]", "")
end

function Media.validate(params)
  local values = {
    title = trim(field(params, "title")),
    original_title = trim(field(params, "original_title")),
    synopsis = trim(field(params, "synopsis")),
    media_type = field(params, "media_type"),
    subtype = field(params, "subtype"),
    progress_unit = field(params, "progress_unit"),
    total_units = trim(field(params, "total_units")),
    library_status = field(params, "library_status", "PLANNED"),
    priority = field(params, "priority", "NORMAL"),
    score = trim(field(params, "score")),
    release_year = trim(field(params, "release_year")),
    comments_markdown = trim(field(params, "comments_markdown")),
    cover_path = trim(field(params, "cover_path")),
    external_mal = trim(field(params, "external_mal")),
    external_anilist = trim(field(params, "external_anilist")),
    tags_text = trim(field(params, "tags_text")),
    genres_text = trim(field(params, "genres_text")),
  }
  local errors = {}

  if values.title == "" then errors.title = "Informe o título." end
  if character_count(values.title) > 255 then errors.title = "O título deve ter no máximo 255 caracteres." end
  if values.original_title ~= "" and character_count(values.original_title) > 255 then
    errors.original_title = "O título original deve ter no máximo 255 caracteres."
  end
  if #values.synopsis > 65000 then errors.synopsis = "A sinopse excede o limite permitido." end
  if #values.comments_markdown > 65000 then errors.comments_markdown = "Os comentários excedem o limite permitido." end
  if #values.cover_path > 500 then errors.cover_path = "O caminho da capa deve ter no máximo 500 caracteres." end
  if values.cover_path ~= "" and not values.cover_path:match("^https?://") and not values.cover_path:match("^/static/covers/[%w%._%-]+$") then
    errors.cover_path = "Use uma URL http(s) ou um arquivo em /static/covers/."
  end
  if values.external_mal ~= "" and not values.external_mal:match("^%d+$") then errors.external_mal = "O ID do MAL deve conter apenas números." end
  if values.external_anilist ~= "" and not values.external_anilist:match("^%d+$") then errors.external_anilist = "O ID do AniList deve conter apenas números." end
  if values.original_title == "" then values.original_title = nil end
  if values.synopsis == "" then values.synopsis = nil end
  if values.comments_markdown == "" then values.comments_markdown = nil end
  if values.cover_path == "" then values.cover_path = nil end
  if values.external_mal == "" then values.external_mal = nil end
  if values.external_anilist == "" then values.external_anilist = nil end

  if not Media.types[values.media_type] then errors.media_type = "Escolha um tipo válido." end
  local subtype_options = Media.subtypes[values.media_type]
  if not subtype_options then
    values.subtype = nil
  elseif values.subtype == "" then
    values.subtype = nil
  elseif not subtype_options[values.subtype] then
    errors.subtype = "Esse subtipo não pertence ao tipo escolhido."
  end

  local expected_unit = {
    ANIME = "EPISODE", MANGA = "CHAPTER", MOVIE = "FILM", SERIES = "EPISODE",
  }
  if values.media_type == "GAME" then
    if values.progress_unit ~= "HOUR" and values.progress_unit ~= "ROUTE" then
      errors.progress_unit = "Jogos usam horas ou rotas."
    end
  elseif values.media_type == "BOOK" then
    if values.progress_unit ~= "CHAPTER" then errors.progress_unit = "Livros usam capítulos." end
  elseif expected_unit[values.media_type] ~= values.progress_unit then
    errors.progress_unit = "A unidade de progresso não combina com o tipo."
  end

  if not Media.statuses[values.library_status] then errors.library_status = "Escolha um status válido." end
  if not Media.priorities[values.priority] then errors.priority = "Escolha uma prioridade válida." end

  if values.score == "" then values.score = nil
  elseif not values.score:match("^%d+$") or tonumber(values.score) > 10 then
    errors.score = "A nota deve ser um número inteiro entre 0 e 10."
  else values.score = tonumber(values.score) end

  if values.release_year == "" then values.release_year = nil
  elseif not values.release_year:match("^%d+$") or tonumber(values.release_year) < 1 or tonumber(values.release_year) > 9999 then
    errors.release_year = "Informe um ano entre 1 e 9999."
  else values.release_year = tonumber(values.release_year) end

  if values.total_units == "" then values.total_units = nil
  else
    local number = tonumber(values.total_units)
    if not number or number < 0 or number > 99999999.99 or not values.total_units:match("^%d+%.?%d*$") then
      errors.total_units = "O total deve ser um número maior ou igual a zero."
    elseif math.abs(number * 100 - math.floor(number * 100 + 0.5)) > 0.00001 then
      errors.total_units = "O total aceita até duas casas decimais."
    elseif values.progress_unit ~= "HOUR" and number % 1 ~= 0 then
      errors.total_units = "Essa unidade aceita apenas totais inteiros."
    elseif values.progress_unit == "FILM" and number ~= 1 then
      errors.total_units = "Filmes têm total igual a 1."
    else values.total_units = number end
  end
  if values.progress_unit == "FILM" then values.total_units = 1 end

  return next(errors) == nil, values, errors
end

return Media
