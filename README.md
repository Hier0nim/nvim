# Neovim 0.13

## With Nix

```sh
nix build .#neovim
./result/bin/nvim
```

## Without Nix

Place this checkout at `~/.config/nvim`. Install Neovim 0.13, Git, a C compiler,
the Tree-sitter CLI, tar, curl, Node.js, npm, Python with pip and venv, ripgrep,
fd and lazygit.

Start Neovim and run:

```vim
:TreesitterUpdateConfigured
:MasonUpdateConfigured
```

Install Zsh or Futhark if you use them. For .NET, add `~/.dotnet/tools` to
`PATH` and run `dotnet tool install -g EasyDotnet --version 3.4.42`.

## Project dependencies

- .NET: install the SDK and open Neovim at the solution root.
- Python: install pytest in the active environment or the project's `.venv`.
- JavaScript and TypeScript: install project dependencies, including Vitest
  if you use it, before opening Neovim.

## Shortcuts

Press `Space` to see shortcuts or `\` for Markdown actions.

Press `-` to open MiniFiles at the current file or `Space e` to open the
working directory. Use `=` to apply edits, `R` to refresh, `g.` to toggle
dotfiles and `gI` to toggle Git-ignored files.
