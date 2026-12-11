-- PHP language definition.

local registry = require("scaffold.languages.registry")

registry.register("php", {
  name = "PHP",
  description = "PHP 8 with Composer and PHPUnit",
  extensions = { "php" },
  runtimes = { "php", "composer" },
  build_systems = { "composer" },
  package_managers = { "composer" },
  templates = { "php-cli" },
  markers = { "composer.json", "composer.lock" },
  comment = "//",
})

return true
