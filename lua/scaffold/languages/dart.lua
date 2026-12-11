-- Dart language definition.

local registry = require("scaffold.languages.registry")

registry.register("dart", {
  name = "Dart",
  description = "Dart 3 with pub; Flutter applications supported",
  extensions = { "dart" },
  runtimes = { "dart", "flutter" },
  build_systems = { "dart", "flutter" },
  package_managers = { "pub" },
  templates = { "dart-cli", "dart-flutter" },
  markers = { "pubspec.yaml", "pubspec.lock", "analysis_options.yaml" },
  comment = "//",
})

return true
