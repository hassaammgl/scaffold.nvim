-- Rust language definition.

local registry = require("scaffold.languages.registry")

registry.register("rust", {
  name = "Rust",
  description = "Rust 2021/2024 with Cargo",
  extensions = { "rs" },
  runtimes = { "cargo", "rustc" },
  build_systems = { "cargo" },
  package_managers = { "cargo" },
  templates = { "rust-cli", "rust-lib" },
  markers = { "Cargo.toml", "Cargo.lock", "rust-toolchain.toml", "rust-toolchain" },
  comment = "//",
})

return true
