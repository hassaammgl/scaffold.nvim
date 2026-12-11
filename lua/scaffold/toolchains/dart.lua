-- Dart / Flutter toolchain profile.

return {
  name = "Dart / Flutter",
  languages = { "dart" },
  groups = {
    {
      name = "Runtime",
      tools = {
        { id = "dart", required = true },
      },
    },
    {
      name = "App framework",
      tools = {
        { id = "flutter" },
      },
    },
  },
}
