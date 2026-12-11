-- Rust toolchain profile.

return {
  name = "Rust",
  languages = { "rust" },
  groups = {
    {
      name = "Runtime",
      tools = {
        { id = "rustc", required = true },
        { id = "cargo", required = true },
        { id = "rustup" },
      },
    },
    {
      name = "Tooling",
      tools = {
        { id = "rustfmt" },
        { id = "cargo-clippy" },
        { id = "rust-analyzer" },
      },
    },
  },
}
