local config = require("lapis.config")

config("development", {
  port = 8080,
  num_workers = 1,
  code_cache = "off",
  secret = require("database.local_secret"),
})
