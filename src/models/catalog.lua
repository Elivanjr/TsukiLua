-- Catálogo de códigos do domínio: fonte única de rótulos e ordem.
-- Listas de formulário e dicionários de tela são derivados daqui.
local C = {}

local function labels_of(order, labels)
  local result = {}
  for _, code in ipairs(order) do result[#result + 1] = { code = code, label = labels[code] } end
  return result
end

C.TYPE_ORDER = { "ANIME", "MANGA", "GAME", "MOVIE", "SERIES", "BOOK" }
C.types = { ANIME = "Anime", MANGA = "Mangá", GAME = "Jogo", MOVIE = "Filme", SERIES = "Série", BOOK = "Livro" }

C.UNIT_ORDER = { "EPISODE", "CHAPTER", "HOUR", "ROUTE", "FILM" }
C.units = { EPISODE = "Episódios", CHAPTER = "Capítulos", HOUR = "Horas", ROUTE = "Rotas", FILM = "Filmes" }

C.STATUS_ORDER = { "PLANNED", "IN_PROGRESS", "ON_HOLD", "DROPPED", "COMPLETED" }
C.statuses = { PLANNED = "Planejado", IN_PROGRESS = "Em andamento", ON_HOLD = "Pausado", DROPPED = "Abandonado", COMPLETED = "Concluído" }

C.PRIORITY_ORDER = { "LOW", "NORMAL", "HIGH" }
C.priorities = { LOW = "Baixa", NORMAL = "Normal", HIGH = "Alta" }

C.subtypes = {
  ANIME = {}, MANGA = { WEBTOON = "Webtoon", CHINESE_MANGA = "Mangá chinês" },
  GAME = { VISUAL_NOVEL = "Visual novel" },
  MOVIE = {}, SERIES = { MINISERIES = "Minissérie" },
  BOOK = { LIGHT_NOVEL = "Light novel" },
}

C.options = labels_of
C.type_options = labels_of(C.TYPE_ORDER, C.types)
C.unit_options = labels_of(C.UNIT_ORDER, C.units)
C.status_options = labels_of(C.STATUS_ORDER, C.statuses)
C.priority_options = labels_of(C.PRIORITY_ORDER, C.priorities)

return C
