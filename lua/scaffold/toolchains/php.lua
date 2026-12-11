-- PHP toolchain profile.

return {
  name = "PHP",
  languages = { "php" },
  groups = {
    {
      name = "Runtime",
      tools = {
        { id = "php", required = true },
      },
    },
    {
      name = "Package manager",
      tools = {
        { id = "composer", required = true },
      },
    },
    {
      name = "Editor tooling",
      tools = {
        { id = "phpactor" },
      },
    },
  },
}
