local M = {}
function M.escape(value, bound_value)
  if type(value) == "table" then
    if bound_value ~= nil and type(bound_value) ~= "table" then
      value = bound_value
    else
      error("html.escape recebeu uma tabela sem valor escalar associado")
    end
  end
  return tostring(value or "")
    :gsub("&", "&amp;")
    :gsub("<", "&lt;")
    :gsub(">", "&gt;")
    :gsub('"', "&quot;")
    :gsub("'", "&#39;")
end
function M.url_encode(value, bound_value)
  if type(value) == "table" then
    if bound_value ~= nil and type(bound_value) ~= "table" then
      value = bound_value
    else
      error("html.url_encode recebeu uma tabela sem valor escalar associado")
    end
  end
  return tostring(value or ""):gsub("([^%w%-%._~])", function(char)
    return string.format("%%%02X", string.byte(char))
  end)
end
return M
