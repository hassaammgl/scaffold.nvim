# Scaffold.nvim

A native, lightweight project and development environment manager for Neovim.

Scaffold.nvim lives entirely inside Neovim. It creates projects from declarative
templates, keeps a small metadata registry, detects languages and build
systems, inspects installed toolchains, and runs project commands in terminal
buffers. It has no required plugin dependencies, no daemon, no background
watcher, and no automatic installation.

- **Native UI**: `vim.ui.select`, `vim.ui.input`, floating windows.
- **Native execution**: `vim.system`, terminal buffers, argv arrays only.
- **Native persistence**: `vim.json` plus atomic registry writes.
- **Extensible**: register languages and templates without patching core code.
- **Safe by default**: no overwrites, no deletion of project files, no silent
  dependency installation, no automatic execution of project configuration.

Requires Neovim **0.11+** (developed and tested against 0.12.x). Linux is the
primary target; Arch Linux and Debian/Ubuntu package names are supported for
optional install plans.

---

## Installation

Scaffold is a plain Neovim runtime directory. Copy or clone it somewhere, then add
that directory to `runtimepath` before calling `setup()`.

```lua
-- ~/.config/nvim/init.lua
vim.opt.rtp:prepend(vim.fn.expand("~/Projects/scaffold.nvim"))

require("scaffold").setup({
  projects_dir = "~/Projects",
  confirm_before_install = true,
})
```

There is no lazy-loading requirement. If you use a plugin manager, point it at
the repository and call `require("scaffold").setup(...)`; Scaffold does not depend on
the manager.

For a quick isolated check:

```sh
nvim --clean --cmd 'set rtp^=/path/to/scaffold.nvim' -c 'Scaffold'
```

`:Scaffold` opens the dashboard. `:ScaffoldCreate` starts the project wizard.

---

## Quick start

1. `:ScaffoldCreate`
2. Choose a language (C, C++, JavaScript, TypeScript, Bun, Python, Java, Lua,
   Rust, PHP, Dart).
3. Choose a project type/template.
4. Choose a runtime, package manager, or build system when the template offers
   more than one.
5. Enter a project name and parent directory.
6. Set template options (for example C++ standard, C++ project kind, Java
   package name and release).
7. Review the file and command preview.
8. Press `<CR>` to create. Existing files are never overwritten.
9. Scaffold optionally runs `git init`, registers the project, and opens it.
10. If the template has dependency commands, Scaffold prints them. It does not run
    them.

Inside a supported project (C, C++, Java, JavaScript, TypeScript, Bun, Python,
Lua, Rust, PHP, Dart), `:ScaffoldNew` opens a picker for language-appropriate
package, module, class, interface, type, test, header, or source files (with
optional language/kind/name arguments; see Code generation below).

The dashboard exposes the same actions:

```
:Scaffold
  Projects    Open, Recent, Search, Current
  Create      New project, New code item, Browse templates
  Development Build, Run, Test, Test explorer, Debug, Format file, Clean,
              Dependencies, Running commands
  Environment Runtimes, Toolchains, Doctor
  Settings    Registry and paths, Unregister project
```

Dashboard keys: `j`/`k` move, `<CR>` select, `g?` help, `q`/`<Esc>` close.
Other screens use `q` to close and may add `r` (refresh) or `i` (install plan).

---

## Commands

| Command | Description |
| --- | --- |
| `:Scaffold` | Open the dashboard. |
| `:ScaffoldCreate` | Start the project creation wizard. |
| `:ScaffoldNew [language] [kind] [name]` | Generate a code item for any built-in language (package, module, class, interface, enum, record, annotation, function, type, struct, trait, mixin, test, header, source). Interactive when arguments are omitted. |
| `:ScaffoldOpen [project\|dir]` | Open a registered project or directory (changes cwd). Without an argument, choose from a list. |
| `:ScaffoldRecent` | Choose from recently opened projects. |
| `:ScaffoldDetect [dir]` | Inspect project markers and confidence. Defaults to the current buffer/cwd. |
| `:ScaffoldBuild` | Build the current project. |
| `:ScaffoldTest` | Run the project test command. |
| `:ScaffoldTestExplorer` | Discover test files and run the whole suite or one selected test file. |
| `:ScaffoldDebug` | Run the current project under a supported CLI debugger in a terminal buffer. |
| `:ScaffoldFormat` | Format the current file with the detected formatter. |
| `:ScaffoldRun` | Run the project. |
| `:ScaffoldClean` | Clean build artifacts (always asks for confirmation). |
| `:ScaffoldTools [tool]` | Show runtime status; with a tool name, show its path, version, and install plan. |
| `:ScaffoldDoctor` | Run `:checkhealth scaffold`. |
| `:ScaffoldInstall [tool]` | Build and confirm an install command for a tool. |
| `:ScaffoldTemplates [language]` | Browse templates. |
| `:ScaffoldRemove [project]` | Remove a project from the registry. **Files are kept.** |
| `:ScaffoldRepair [project\|dir]` | Add the missing `compile_flags.txt`/`.clangd`/`.clang-format` to an existing C/C++ project (never overwrites). |
| `:ScaffoldCancel` | List running Scaffold commands and cancel one. |

Commands complete project names, directories, language ids, code kinds, and
tool names where applicable. Scaffold installs **no global keymaps** unless you configure
them (see below).

---

## Configuration

`require("scaffold").setup()` is optional; defaults are usable. Options are merged
over the defaults, so calling `setup()` more than once is safe.

```lua
require("scaffold").setup({
  projects_dir = "~/Projects",           -- where new projects are created
  registry_path = vim.fn.stdpath("data") .. "/scaffold/projects.json",
  templates_dir = "~/Projects/scaffold-templates", -- optional external templates
  confirm_before_install = true,         -- ask before package installation
  confirm_before_project_commands = true, -- first run of project commands
  open_after_create = true,              -- prompt default in the wizard
  allow_lua_project_config = true,       -- set false to disable .scaffold.lua
  runtime_cache_ttl = 300,               -- seconds; 0 disables version caching
  command_window = "float",              -- "float" (default) or "split"
  float = { width = 0.8, height = 0.5, border = "rounded" },
  terminal_split = "botright 14split",   -- split used when command_window = "split"
  keymaps = {},                          -- no global maps unless populated
})
```

Optional keymaps (Scaffold refuses to overwrite an existing mapping):

```lua
require("scaffold").setup({
  keymaps = {
    dashboard = "<leader>fp",
    create = "<leader>fn",
    open = "<leader>fo",
    recent = "<leader>fr",
    detect = "<leader>fd",
    build = "<leader>fb",
    test = "<leader>ft",
    run = "<leader>fx",
    clean = "<leader>fc",
    tools = "<leader>fy",
    doctor = "<leader>fh",
    install = "<leader>fi",
    templates = "<leader>fm",
    remove = "<leader>fR",
    cancel = "<leader>fk",
  },
})
```

---

## Supported templates

Built-in templates are declarative and versioned.

| Language | Template ids |
| --- | --- |
| C | `c-cmake`, `c-make`, `c-raylib` |
| C++ | `cpp-cmake`, `cpp-make`, `cpp-qt`, `cpp-raylib` |
| JavaScript | `js-vanilla`, `js-express` |
| TypeScript | `ts-node`, `ts-bun` |
| Bun | `bun-ts` |
| Python | `python-cli`, `python-fastapi`, `python-uv` |
| Java | `java-maven`, `java-gradle`, `java-plain` |
| Lua | `lua-cli`, `lua-nvim-plugin` |
| Rust | `rust-cli`, `rust-lib` |
| PHP | `php-cli` |
| Dart | `dart-cli`, `dart-flutter` |

C++ templates support C++17/20/23/26, console or library layouts, Qt 6
(Widgets or Qt Quick/QML) and raylib. Lua templates cover a plain CLI script and
a Neovim plugin skeleton (module, `plugin/` entry, help file, zero-dependency
tests). JavaScript,
TypeScript, and Bun templates support npm, pnpm, yarn, and Bun package
managers where applicable. Python templates use a `src/` layout and do not
create a virtual environment automatically; `python-uv` adds a root `main.py`
that imports the generated package and uses `uv sync` for the environment.
Java templates ask for a Java package name during project creation (validated
and required; no hardcoded package) and use it for source directories, package
declarations, Maven `groupId`/`mainClass`, Gradle `group`/`mainClass`, and plain
Java commands. Maven/Gradle templates generate the standard layout used by
IntelliJ IDEA (`src/main/java`, `src/main/resources`, `src/test/java`,
`src/test/resources`, `.editorconfig`, resource dirs kept with `.gitkeep`);
`java-maven` configures `maven-compiler-plugin` with the selected release.
They expect `mvn`/`gradle`; `java-plain` needs `javac` and `java`. Rust templates use
Cargo (edition 2021 or 2024). `php-cli` sets up Composer autoloading and
PHPUnit. `dart-cli` uses `dart pub` and `dart test`; `dart-flutter` is a
minimal Flutter counter app.

Runtime detection recognizes: `gcc`, `g++`, `clang`, `clang++`, `clangd`,
`make`, `cmake`, `ninja`, `gdb`, `node`, `npm`, `pnpm`, `yarn`, `bun`, `tsc`,
`python3`, `pip`, `pipx`, `ruff`, `basedpyright`, `pytest`, `java`, `javac`,
`mvn`, `gradle`, `jdtls`, `lua`, `luajit`, `luarocks`, `cargo`, `rustc`,
`rustup`, `rustfmt`, `cargo-clippy`, `rust-analyzer`, `php`, `composer`,
`phpactor`, `dart`, `flutter`, and `git`.

Scaffold never starts a language server to check whether it is installed. Version
checks are executed only when a status screen or API call asks for them, and
are cached for `runtime_cache_ttl`.

---

## Build, test, run, clean

Command resolution is deterministic:

1. Explicit argv passed through the API.
2. Project configuration (`.scaffold.json`, or approved `.scaffold.lua`).
3. Commands recorded in the registry when the project was created.
4. The template's commands, re-rendered with stored options.
5. Build-system heuristics (`CMakeLists.txt`, `Makefile`, `package.json`,
   `pyproject.toml`, `pom.xml`, `build.gradle`, `Cargo.toml`,
   `composer.json`, `pubspec.yaml`, `go.mod`, ...).

Commands always run as argv arrays with an explicit working directory. Nothing
is passed through a shell. Long-running commands run in a terminal buffer and
can be cancelled with `:ScaffoldCancel`; Scaffold does not block the editor.

A newly created CMake project has no `build/` directory yet, so the first Build
configures with CMake and tells you to Build again to compile.

Project-provided commands are confirmed once per Neovim session. Clean commands
always ask for confirmation. Registry/template commands recorded by Scaffold run
without an extra prompt.

Dependency workflows add a command only when its executable is on `PATH`. If a
required tool such as `mvn` or `gradle` is missing, the plan lists it under
missing tools and install returns `missing required tool(s): ...` instead of
prompting and failing; use `:ScaffoldInstall <tool>` first. Process helpers also
report `command not found: <tool>` for any other missing executable.

---

## Python / uv environments

For Python projects Scaffold resolves an interpreter in this order:
`$VIRTUAL_ENV`, `<project>/.venv`, `<project>/venv` (each only when `bin/python`
exists), then `python3` or `python` on `PATH`. uv projects are recognized by
`uv.lock` or a plain-text `[tool.uv]` section in `pyproject.toml`.

Recorded and template commands whose first argument is exactly `python` or
`python3` are rewritten to the virtualenv interpreter at resolve time. Explicit
argv passed to `run_command()` and `.scaffold.*` commands are never rewritten.
Python test heuristics use `uv run pytest` when uv is available, otherwise the
virtualenv interpreter, otherwise `python3 -m pytest`.

To point Pyright/basedpyright at the same interpreter, opt in with the LSP hook.
Scaffold does not start or configure an LSP client itself:

```lua
vim.lsp.config("basedpyright", {
  before_init = require("scaffold").python_lsp_before_init,
})
vim.lsp.enable("basedpyright")
```

Generated `python-uv` and `python-cli` projects use a `src/` layout, so their
`[tool.pyright]` section also sets `extraPaths = ["src"]`. Existing projects
can add the same line to `[tool.pyright]`, or rely on the hook. The hook adds
`<project>/src` to `python.analysis.extraPaths` and
`basedpyright.analysis.extraPaths` when it exists, so imports such as
`from pkg.custom import ...` resolve. basedpyright also honors `[tool.pyright]`
in `pyproject.toml`.

`scaffold.python_env(path)` returns `{ root, venv, python, uv, uv_available }`
and `scaffold.python_path(path)` returns only the interpreter. A language server
keeps the interpreter it chose at startup, so run `:LspRestart` after `.venv`
changes.

---

## Java / JDTLS

Java templates ask for your package name and generate the IntelliJ-style
layout under it: `src/main/java`, `src/main/resources`, `src/test/java`,
`src/test/resources` (resource dirs kept with `.gitkeep`), `.editorconfig`,
clean `.gitignore` entries for IDE and Eclipse metadata, and README hints.
`java-maven` sets the selected release in `maven.compiler.release` and
`maven-compiler-plugin`; `java-gradle` configures the matching Java toolchain.

To use jdtls with Neovim 0.11+ LSP, opt in with the config helper. Scaffold
does not start or configure an LSP client by itself:

```lua
local scaffold = require("scaffold")
vim.lsp.config("jdtls", scaffold.java_lsp_config())
vim.lsp.enable("jdtls")
```

`java_lsp_config([path], [opts])` returns a `vim.lsp.config("jdtls", ...)`
config with `filetypes = { "java" }` and Maven/Gradle `root_markers` (`pom.xml`,
`build.gradle`, `build.gradle.kts`, `settings.gradle`, `settings.gradle.kts`,
`.git`). The launcher is `jdtls -data <workspace>`, using a stable per-project
workspace under `stdpath("cache")/scaffold/jdtls/`. Settings enable automatic
build configuration updates, null analysis, signature help, and FernFlower
decompilation. Maven or Gradle importing is enabled only when the project root
has `pom.xml` or `build.gradle`/`build.gradle.kts`; plain Java projects get
`java.project.sourcePaths = { "src" }` and `java.project.outputPath = "out"`.
This gives IDE-like completion, diagnostics, navigation, and imports, and user
settings take precedence over defaults.

Options: `cmd` overrides the launcher argv (`-data <workspace>` is appended
unless present, for example a Mason or jar launcher); `workspace` sets the data
directory; `settings` merges extra jdtls settings. `java_lsp_workspace(path)`
returns the workspace path without creating it. If `jdtls` is missing, install
it with `:ScaffoldInstall jdtls` or pass `opts.cmd`.

For an existing jdtls config, `java_lsp_before_init(_, config)` merges the same
settings (include `settings = {}` when using Neovim 0.11):

```lua
vim.lsp.config("jdtls", {
  cmd = { "jdtls" },
  settings = {},
  before_init = require("scaffold").java_lsp_before_init,
})
```

---

## Code generation (all built-in languages)

`:ScaffoldNew` (or the dashboard's **New code item**) creates a source item
inside the current project. With no arguments it detects the language from the
current buffer/project and prompts for the kind and name. Any built-in language
can also be selected explicitly.

```vim
:ScaffoldNew                              " interactive picker
:ScaffoldNew java class                   " prompt for name and package
:ScaffoldNew java class myapp.Greeter
:ScaffoldNew java package myapp.service
:ScaffoldNew cpp class app::Widget        " header and .cpp
:ScaffoldNew cpp header app/foo
:ScaffoldNew python class models.User
:ScaffoldNew lua module myplugin.utils
:ScaffoldNew rust struct User
:ScaffoldNew php class Invoice
:ScaffoldNew dart mixin Logging
:ScaffoldNew javascript test greet
```

Supported kinds per language:

| Language | Kinds |
| --- | --- |
| C | `header`, `source` |
| C++ | `class`, `struct`, `interface`, `enum`, `header`, `source` |
| Java | `package`, `class`, `interface`, `enum`, `record`, `annotation`, `test` |
| JavaScript | `module`, `class`, `function`, `test` |
| TypeScript | `module`, `class`, `interface`, `type`, `test` |
| Bun | `module`, `class`, `interface`, `test` |
| Python | `package`, `module`, `class`, `test` |
| Lua | `module`, `test` |
| Rust | `module`, `struct`, `enum`, `trait`, `test` |
| PHP | `class`, `interface`, `enum`, `trait`, `test` |
| Dart | `class`, `enum`, `mixin`, `test` |

Layout conventions follow the generated templates: C/C++ use `include/` and
`src/`; Java uses Maven/Gradle `src/main/java` and `src/test/java` (plain Java
uses `src`); JS/TS/Bun use `src/` and `test/`; Python uses `src/` when present
and `tests/`; Lua uses `lua/` or `src/` and `tests/`/`spec/`; Rust uses `src/`
and `tests/`; PHP uses PSR-4 `src/`/`tests/` from `composer.json`; Dart uses
`lib/` (or `bin/`) and `test/`. Existing files are never overwritten unless
the API is called with `opts.overwrite = true`. Generated files open in the
editor after creation. Generators create new files only; declare new Rust/
Python/PHP/Dart/Lua modules in your project exports/imports as needed.

Java details: for types, the generator prompts for the package name (prefilled
from the current buffer's directory); qualified names like `myapp.Greeter` skip
that prompt. `package` creates the matching directory (pass
`package_info = true` to the API to also write `package-info.java`). New types
are `public` by default; `test` writes a JUnit 5 test under the test source root
(Maven/Gradle templates include JUnit 5; plain Java needs test setup).

C++ details: headers go under `include/<single-dir>` when an include layout
exists (for example `include/<project_slug>`), otherwise `src`; sources go
under `src` (or `source`). Names such as `app::Widget` add a namespace block.
`class`/`struct` create header and `.cpp` unless `header_only = true`;
`interface` creates a header with virtual destructor, deleted copy/move, and a
protected constructor; `enum` is scoped unless `scoped = false`. If your
`CMakeLists.txt` lists source files explicitly, add new `.cpp` files to the
target; the Makefile template picks up `src/*.cpp` automatically.

The plan-first API is:

```lua
local scaffold = require("scaffold")

local languages = scaffold.generator_kinds("python")
local plan = scaffold.plan_item("java", "interface", "myapp.Greeter")
local result = scaffold.generate_item("rust", "struct", "User")
```

Options: `path` (source file or directory context), `root` (override project
root), `source_root`/`test_source_root`, `source_dir`/`header_dir`,
`header_ext`/`source_ext`, `package`, `package_info`, `public`, `namespace`,
`header_only`, `scoped`, and `overwrite`.

---

## Test explorer, debugging, formatting

`:ScaffoldTestExplorer` discovers test files (Java, JS/TS/Bun, Python, Lua,
Rust, PHP, Dart, and test files under `tests/` for C/C++) and lets you run all
tests or a single file. `:ScaffoldTest` still runs the normal project test
command. Per-file commands use Maven/Gradle test filters, `pytest`/`unittest`,
`node --test`/`bun test`/local `tsx`, `cargo test --test`, PHPUnit, `dart`/
`flutter test`, `lua`/`busted`/headless `nvim`, and `ctest -R` where applicable.

`:ScaffoldDebug` opens an interactive CLI debugger in a terminal buffer:
`gdb`/`lldb` for C/C++, `rust-gdb`/`gdb`/`lldb` for Rust, `jdb` for Java
(requires compiled classes and a JDK), `pdb` for Python (mapped from the run
command), `node inspect` for JavaScript (TypeScript needs compiled `dist/`
output), and `phpdbg` for PHP. Lua and Dart return a clear message because they
need an editor/DAP debugger; nothing is installed automatically. The public
`scaffold.debug_command(opts)` helper returns the resolved argv/cwd spec without
running it.

`:ScaffoldFormat` formats the current file using an existing tool: `clang-format`
(C/C++/Java fallback), `google-java-format` (Java), local `prettier` (JS/TS/Bun),
`ruff`/`black` (Python), `stylua` (Lua), `rustfmt` (Rust), `php-cs-fixer`/
`phpcbf` (PHP), or `dart format`. Unsaved buffers are not overwritten.

For LSP setup, `scaffold.lsp_config(language, path, opts)` returns opt-in
config tables (`filetypes`, `root_markers`, detected `cmd`, `settings`) for all
built-in languages; Java delegates to `java_lsp_config`. Scaffold still never
starts or enables a server itself:

```lua
vim.lsp.config("clangd", require("scaffold").lsp_config("cpp"))
vim.lsp.enable("clangd")
```

---

## Project configuration

`.scaffold.json` is declarative and is read automatically:

```json
{
  "language": "typescript",
  "runtime": "bun",
  "package_manager": "bun",
  "commands": {
    "build": ["bun", "run", "build"],
    "test": ["bun", "test"],
    "run": ["bun", "run", "dev"]
  }
}
```

Command entries may also include a working directory:

```json
{
  "commands": {
    "build": { "argv": ["make", "-C", "native"], "cwd": "native" }
  }
}
```

`.scaffold.lua` is executable Lua and is **never loaded silently**. The first time
a project's `.scaffold.lua` is needed, Scaffold asks for approval for that session.
The file is evaluated with a restricted environment (no `io`, `os`, `package`,
`require`, or `vim`), but treat it as executable code: only approve projects
you trust. Set `allow_lua_project_config = false` to disable it entirely.

```lua
return {
  language = "typescript",
  runtime = "bun",
  package_manager = "bun",
  commands = {
    build = { "bun", "run", "build" },
    test = { "bun", "test" },
    run = { "bun", "run", "dev" },
  },
}
```

The registry stores metadata only. `.scaffold.json` / `.scaffold.lua` describes a
project's own configuration. Unregistering a project never deletes files.

---

## Custom languages and templates

```lua
require("scaffold").register_language("rust", {
  name = "Rust",
  extensions = { "rs" },
  runtimes = { "rustc", "cargo" },
  build_systems = { "cargo" },
  templates = { "rust-binary" },
  markers = { "Cargo.toml" },
})

require("scaffold").register_template({
  id = "rust-binary",
  name = "Rust binary",
  language = "rust",
  version = 1,
  files = {
    ["src/main.rs"] = 'fn main() { println!("Hello from {{project_name}}"); }\n',
    ["Cargo.toml"] = '[package]\nname = "{{project_slug}}"\nversion = "0.1.0"\nedition = "2021"\n',
    [".gitignore"] = "/target/\n",
  },
  commands = {
    build = { "cargo", "build" },
    run = { "cargo", "run" },
    test = { "cargo", "test" },
  },
})
```

Templates are data. File paths are validated against traversal and absolute
paths, file contents may be strings or functions of the render context, and
existing files are skipped unless the API is explicitly told to overwrite.

Render context variables include `project_name`, `project_slug`,
`project_module`, `project_path`, `selected_language`, `selected_runtime`,
`selected_build_system`, `selected_package_manager`, `template_id`, `year`,
`date`, `author`, plus every template option both as its own name and as
`selected_<option>` (for example `standard` and `selected_standard`). When a
template has a `package` option, `package_path` is also available (`com.acme`
becomes `com/acme`) for source paths.

Template options support `input`, `select`, and `confirm` types:

```lua
options = {
  standard = { type = "select", values = { "17", "20", "23" }, default = "23" },
  tests = { type = "confirm", default = true },
  author = { type = "input", default = "" },
}
```

External templates can be placed in the configured `templates_dir`. Each `.lua`
file returns a template table or `{ templates = { ... } }`. External modules run
in a restricted environment; they are trusted local code, not a hard sandbox.

See `templates/README.md` for an external template example.

---

## Registry

Default path: `vim.fn.stdpath("data") .. "/scaffold/projects.json"`.

Each record looks like:

```json
{
  "id": "unique-project-id",
  "name": "my-project",
  "path": "/home/user/Projects/my-project",
  "language": "cpp",
  "template": "cpp-cmake",
  "runtime": "g++",
  "build_system": "cmake",
  "package_manager": null,
  "created_at": 0,
  "last_opened": 0,
  "commands": {}
}
```

Features: registration, duplicate prevention, unregistration (metadata only),
opening, recent projects, search, rename, metadata updates, missing-path
detection and pruning, schema versioning and migration, and corrupt-file
backups (`.corrupt-<timestamp>`). Writes are atomic: a temp file is fsynced and
renamed over the target.

If the registry is corrupt, Scaffold keeps a backup and starts from an empty
registry instead of crashing. Project files are never touched.

---

## Security model

- argv arrays only; no shell interpolation or concatenation.
- project names, template paths, destinations, and commands are validated.
- path traversal and absolute template paths are rejected.
- existing files are never overwritten during project creation or code
  generation (unless the generator API explicitly receives
  `overwrite = true`).
- unregistering or pruning never deletes project files.
- `.scaffold.lua` and external templates are not loaded silently; `.scaffold.lua`
  requires approval, and both run with restricted globals.
- no automatic runtime or dependency installation.
- install plans show the exact command and require confirmation; Scaffold never
  runs sudo on its own, never uses AUR helpers, and only maps pacman/apt
  packages.
- no language server is started for detection.
- no background daemon, watcher, polling, or indexing.

The sandbox for configuration/template Lua reduces accidental access; it is not
a security boundary against deliberately malicious code. Only approve files you
trust.

---

## Public API

```lua
local scaffold = require("scaffold")

scaffold.setup(opts)                         -- merge configuration
scaffold.create_project(opts)                -- create (or plan with dry_run)
scaffold.open_project(target)                -- registry record, id, or path
scaffold.detect_project(path)                -- detection result or nil, err
scaffold.python_env(path)                    -- { root, venv, python, uv, uv_available }
scaffold.python_path(path)                   -- resolved Python interpreter or nil
scaffold.python_lsp_before_init(_, config)   -- opt-in LSP before_init hook
scaffold.java_lsp_config(path, opts)         -- opt-in jdtls config table
scaffold.java_lsp_before_init(_, config)     -- opt-in jdtls settings hook
scaffold.java_lsp_workspace(path)            -- stable jdtls workspace path
scaffold.generator_kinds(language)           -- supported item kinds
scaffold.plan_item(language, kind, name, opts)     -- validate; write nothing
scaffold.generate_item(language, kind, name, opts) -- generate files, never overwrite
scaffold.find_tests(opts)                    -- discover test files
scaffold.debug_command(opts)                 -- resolve CLI debugger argv/cwd
scaffold.format_file(opts)                   -- format a file with detected formatter
scaffold.lsp_config(language, path, opts)    -- opt-in LSP config table (no auto-start)
scaffold.get_current_project()               -- registry record or detected project
scaffold.run_command(kind_or_argv, opts)     -- build/test/run/clean or argv
scaffold.projects()                          -- all registry records
scaffold.project(id)                         -- one record
scaffold.register_project(record)            -- register metadata
scaffold.unregister_project(id)              -- remove metadata (keeps files)
scaffold.recent_projects(limit)              -- recent records
scaffold.search_projects(query)              -- search by name/path/language
scaffold.languages()                         -- language definitions
scaffold.templates(language)                 -- template definitions
scaffold.register_language(id, definition)
scaffold.register_template(template)
scaffold.refresh_tools()                     -- refresh runtime detection
scaffold.install_tool(tool)                  -- show plan + confirm + terminal
scaffold.cancel_commands()                   -- cancel all Scaffold jobs
scaffold.open_dashboard()
scaffold.events()                            -- in-process event bus
```

`create_project` accepts `name`, `language`, `template`, `parent_dir`,
`runtime`, `build_system`, `package_manager`, `options`, `git`, `open`, and
`dry_run`. With `dry_run = true` it returns the plan without writing anything.

Events: `project_created`, `project_opened`, `project_registered`,
`project_unregistered`, `project_updated`, `job_started`, `job_exited` (see
`lua/scaffold/core/events.lua` for the exact payloads).

Errors are returned as `nil, message`, often with a third metadata table. Scaffold
does not throw for ordinary validation and process failures.

---

## Health check

```vim
:checkhealth scaffold
```

Checks Neovim version, registry readability/schema, missing project paths,
projects directory, template and language counts, external template directory,
`git`, package-manager detection, and common runtimes. It does not run version
checks or start language servers.

---

## Testing

The test suite is dependency-free and runs in a clean headless Neovim:

```sh
nvim --headless --clean -u NONE -l tests/run.lua
```

76 tests cover validation, path traversal, filesystem safety, registry
recovery/schema migration, detection, runtime parsing, template rendering,
project creation, command resolution, process behavior, extension APIs, user
commands, and health checks. Tests skip missing toolchains; they only execute
real build commands in the separate integration smoke test described in
`CONTRIBUTING.md`. An optional headless UI wiring test is available at
`tests/ui_smoke.lua`.

Filter by name:

```sh
SCAFFOLD_TEST_FILTER=registry nvim --headless --clean -u NONE -l tests/run.lua
```

---

## Known limitations

- Neovim 0.11+ is required; older versions are not supported.
- The install workflow only understands `pacman` and `apt`, and only package
  names listed in `lua/scaffold/runtimes/installer.lua`. It never uses AUR
  helpers. Tools without a mapping get a manual hint instead.
- Built-in templates are intentionally small starters. They do not install
  frameworks or pin lockfiles. Java templates generate IntelliJ-style
  Maven/Gradle/plain layouts but require an existing Maven, Gradle, or JDK
  installation. C++ code generation writes new files only; add generated
  `.cpp` files to CMake targets whose `CMakeLists.txt` lists sources explicitly.
- The MVP ships 20 templates. Hono, Flask, Django, Spring Boot, and
  Ninja-specific project scaffolds are not built in; they can be added through
  the language/template extension API (see `templates/README.md`) without
  patching Scaffold.
- Runtime version parsing is heuristic (`X.Y.Z`, then `X.Y`, then `X`).
- Detection is marker-based and bounded; it inspects a directory and its
  parents (plus `src/` for C/C++ source hints), not an entire repository. Only
  registered languages are reported: `Cargo.toml`/`go.mod` markers become
  active after registering `rust`/`go` through the extension API.
- `.scaffold.lua` approval is per Neovim session, keyed by file path.
- Windows paths are not a supported configuration target. Core filesystem
  helpers are mostly portable, but package management and shell-free terminal
  behavior are tested on Linux only.
- Scaffold does not auto-start or manage LSP clients, formatters, or debuggers.
  Opt-in helpers (`python_lsp_before_init`, `java_lsp_config`,
  `java_lsp_before_init`) only build configuration that you wire into
  `vim.lsp.config()`/`vim.lsp.enable()`. `:ScaffoldDebug`/`:ScaffoldFormat` use
  existing CLI tools on PATH; Lua/Dart still need an editor DAP client for
  interactive debugging. A language server keeps the binary or interpreter it
  chose at startup, so run `:LspRestart` after changing it.

---

## Documentation and license

- Vim help: `:help scaffold.nvim` (source: `doc/scaffold.txt`)
- Contributing: `CONTRIBUTING.md`
- Changelog: `CHANGELOG.md`
- License: MIT (`LICENSE`)
# scaffold.nvim
# scaffold.nvim
