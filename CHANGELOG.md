# Changelog

All notable changes to Scaffold.nvim are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- New language profiles: `rust` (Cargo), `php` (Composer, PHPUnit), and `dart`
  (pub, Flutter).
- New templates: `rust-cli`, `rust-lib` (edition 2021 or 2024), `php-cli`
  (PSR-4 autoloading + PHPUnit), `dart-cli`, and `dart-flutter`.
- Toolchain profiles, runtime detection, and pacman/apt install mappings for
  `cargo`, `rustc`, `rustup`, `rustfmt`, `cargo-clippy`, `rust-analyzer`,
  `php`, `composer`, `phpactor`, `dart`, and `flutter`.
- Project detection and dependency/command heuristics for `Cargo.toml`,
  `composer.json`, and `pubspec.yaml` (`pubspec.yaml` with a `flutter:` SDK
  dependency resolves to Flutter).
- C/C++ projects now ship editor hints so the language and the standard are
  known before the first build:
  - `compile_flags.txt`: `-std=c++17|20|23|26` (C++), `-std=c11|17|23` (C),
    plus `-Wall -Wextra` and `-Iinclude` for CMake libraries. This is clangd's
    fallback flags database while `compile_commands.json` does not exist yet.
  - `.clangd`: parses headers in the project's own language
    (`-xc++-header` for C++, `-xc-header` for C) instead of clangd's C++
    default for `.h`.
  - `.clang-format`: a project-local formatting style, copied from
    `~/.clang-format` when present (otherwise a prettier-like default: 4-space
    indent, attached braces, no column limit), so clones format consistently.
- C++26 as a standard option in `cpp-cmake` and `cpp-make`.
- New templates: `cpp-qt` (Qt 6 Widgets or Qt Quick/QML), `cpp-raylib`,
  `c-raylib`, `python-uv` (`cli` or `fastapi`, virtualenv managed by uv),
  `lua-cli`, and `lua-nvim-plugin`.
- New `lua` language profile (Lua 5.1+/LuaJIT, luarocks, stylua/luacheck/busted).
- Runtime/tool entries for `uv`, `lua`, `luajit`, `luarocks`, `luacheck`,
  `busted`, with pacman/apt install mappings.
- `:ScaffoldRepair [project|dir]`: backfills `compile_flags.txt` + `.clangd`
  + `.clang-format` into existing C/C++ projects, reading the language/standard
  from `CMakeLists.txt` or the Makefile. Never overwrites files.
- Standard/compiler compatibility check before creating a project: C++26 needs
  GCC >= 15 / Clang >= 21 / CMake >= 3.30 (C++23: 13 / 17 / 3.20, and so on).
  The error names the detected version and what to upgrade.
- `:checkhealth scaffold` reports the highest C and C++ standard the installed
  toolchain can build.
- `compile_commands.json` is ignored in the Makefile templates too.

### Fixed

- Running a project command (`:ScaffoldBuild`/`Test`/`Run`, installs) no longer
  turns the buffer you are editing into a terminal. `:split` + `termopen` used
  the current buffer, which replaced the open file with a terminal buffer; each
  run now gets its own scratch buffer and window. The window is a centered float
  by default (`command_window = "float"`, `float = { ... }`), closeable with
  `q` / `<Esc>`, and finished jobs no longer leave `scaffold://` buffers behind.
- clangd produced bogus diagnostics on a freshly generated C/C++ project
  (`No template named 'expected'`, `No member named 'println'`, `file not found`
  for the project's own headers) because no compilation database or flags
  existed before the first configure/build.

## [0.1.0] - 2026-11-03

Initial MVP.

### Added

- Native dashboard (`:Scaffold`) with keyboard navigation and a `vim.ui.select`
  fallback for small terminals.
- Project creation wizard (`:ScaffoldCreate`) with language, template, runtime,
  package manager/build system, name, parent directory, template options,
  preview, explicit confirmation, optional `git init`, registration, and
  optional opening.
- Project registry (`stdpath("data")/scaffold/projects.json`) with registration,
  duplicate prevention, unregistration (files kept), rename, metadata updates,
  recent projects, search, missing-path detection/pruning, schema versioning and
  migration, atomic writes, and corrupt-file backups.
- Declarative template engine with `{{variable}}` rendering, function-valued
  files, option defaults, path validation, previews, no-overwrite behavior,
  and command resolution.
- Fourteen built-in templates across C, C++, JavaScript, TypeScript, Bun,
  Python, and Java:
  `c-cmake`, `c-make`, `cpp-cmake`, `cpp-make`, `js-vanilla`, `js-express`,
  `ts-node`, `ts-bun`, `bun-ts`, `python-cli`, `python-fastapi`, `java-maven`,
  `java-gradle`, `java-plain`.
- Language registry with built-in definitions and a runtime extension API.
- Runtime detection for compilers, build tools, language runtimes, package
  managers, Python tooling, Java tooling, and Git, with semantic-version
  extraction, in-memory TTL caching, and manual refresh.
- Toolchain profiles for C/C++, Node/TypeScript, Bun, Python, and Java.
- Installation planning for pacman and apt with exact-command previews,
  explicit confirmation, sudo only in the user-approved terminal command, and
  no AUR helper usage.
- Build, test, run, and clean managers with deterministic command resolution
  (explicit argv, project config, registry, template, heuristics), argv-only
  execution, explicit cwd, terminal buffers, cancellation, and first-run
  confirmation for project-provided commands.
- Declarative `.scaffold.json` project configuration loaded automatically, and
  executable `.scaffold.lua` with per-session approval and a restricted Lua
  environment.
- Project detection by markers with confidence scores, multiple candidates,
  monorepo awareness, Git-root discovery, and bounded source-extension hints.
- `:ScaffoldOpen`, `:ScaffoldRecent`, `:ScaffoldDetect`, `:ScaffoldBuild`, `:ScaffoldTest`,
  `:ScaffoldRun`, `:ScaffoldClean`, `:ScaffoldTools`, `:ScaffoldDoctor`, `:ScaffoldInstall`,
  `:ScaffoldTemplates`, `:ScaffoldRemove`, and `:ScaffoldCancel`.
- Native screens for runtimes, toolchains, templates, projects, settings,
  dependencies, jobs, project details, detection, installation, and doctor.
- Runtime and toolchain inspection that never starts language servers.
- `:checkhealth scaffold` reporting version, registry health, schema, missing
  paths, projects directory, template/language counts, package manager, and
  common tool availability.
- Public Lua API for projects, registry operations, detection, command
  execution, language/template registration, tool refresh/installation,
  cancellation, dashboard access, and events.
- Dependency-free headless test suite (76 tests) plus optional real-toolchain
  integration and headless UI smoke tests.

### Fixed during MVP development

- Function-valued template files now render `{{variables}}` in their returned
  content instead of writing unresolved placeholders.
- Availability-only runtime checks no longer populate the version cache with a
  version-less entry.
- Render contexts expose both `selected_*` and short aliases such as
  `runtime`, `build_system`, and `package_manager`, so template command
  functions resolve correctly.
- Fresh CMake projects configure before building instead of failing because
  `build/` does not exist yet.
- Clean commands always prompt, even when the resolved command was cached or
  recorded in the registry.
- Child processes inherit the user environment (notably `PATH` and `HOME`).
- Detection scans common `src/` directories for C/C++ source hints without
  walking an entire project tree.

### Security

- argv arrays only; no shell interpolation.
- Project names, destinations, template paths, and commands are validated.
- Path traversal and absolute template paths are rejected.
- Creation never overwrites existing files.
- Unregistering never deletes project files.
- `.scaffold.lua` is never loaded silently.
- No automatic installation, sudo, AUR helpers, language-server startup,
  daemon, watcher, or periodic polling.
