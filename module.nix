inputs:
{
  config,
  wlib,
  lib,
  pkgs,
  ...
}:
{
  imports = [ wlib.wrapperModules.neovim ];

  options.nvim-lib.neovimPlugins = lib.mkOption {
    readOnly = true;
    type = lib.types.attrsOf wlib.types.stringable;
    default = config.nvim-lib.pluginsFromPrefix "plugins-" inputs;
  };

  config.settings.config_directory = ./.;

  config.binName = "nvim";
  config.settings.aliases = [ "vim" ];

  options.settings.colorscheme = lib.mkOption {
    type = lib.types.str;
    default = "kanagawa-paper-ink";
  };

  config.specs.colorscheme = {
    lazy = true;
    data = with pkgs.vimPlugins; [
      (kanagawa-paper.overrideAttrs { pname = "kanagawa-paper.nvim"; })
      onedarkpro-nvim
    ];
  };

  config.specs.lze = [
    config.nvim-lib.neovimPlugins.lze
    {
      data = config.nvim-lib.neovimPlugins.lzextras;
      name = "lzextras";
    }
  ];

  config.specs.nix = {
    data = null;
    runtimePkgs = with pkgs; [
      nixd
      nixfmt
    ];
  };

  config.specs.web = {
    lazy = true;
    data = pkgs.vimPlugins.neotest-vitest;
    runtimePkgs = with pkgs; [
      typescript
      typescript-language-server
      vscode-langservers-extracted
      yaml-language-server
      prettierd
    ];
  };

  config.specs.lua = {
    after = [ "general" ];
    lazy = true;
    data = with pkgs.vimPlugins; [
      lazydev-nvim
    ];
    runtimePkgs = with pkgs; [
      lua-language-server
      stylua
    ];
  };

  config.specs.dotnet = {
    lazy = true;
    data = [
      pkgs.vimPlugins.easy-dotnet-nvim
    ];
    runtimePkgs = [
      (pkgs.callPackage ./pkgs/easydotnet.nix { })
    ];
  };

  config.specs.futhark = {
    data = pkgs.vimPlugins.futhark-vim;
    runtimePkgs = [ pkgs.futhark ];
  };

  config.specs.testing = {
    enable = lib.mkDefault (config.specs.python.enable || config.specs.web.enable);
    lazy = true;
    data = with pkgs.vimPlugins; [
      neotest
      nvim-nio
    ];
  };

  config.specs.python = {
    lazy = true;
    data = pkgs.vimPlugins.neotest-python;
    runtimePkgs = with pkgs; [
      ty
      ruff
      uv
      (if config.specs.debug.enable then python3.withPackages (ps: [ ps.debugpy ]) else python3)
    ];
  };

  config.specs.shell = {
    lazy = true;
    data = with pkgs.vimPlugins; [
      nvim-lint
    ];
    runtimePkgs = with pkgs; [
      bash-language-server
      shellcheck
      shfmt
      zsh
    ];
  };

  config.specs.debug = {
    lazy = true;
    data =
      with pkgs.vimPlugins;
      [
        nvim-dap
        nvim-dap-view
      ]
      ++ lib.optional config.specs.python.enable nvim-dap-python;
  };

  config.specs.general = {
    after = [ "lze" ];
    runtimePkgs = with pkgs; [
      lazygit
      tree-sitter
      ripgrep
      fd
      git
    ];
    lazy = true;
    data = with pkgs.vimPlugins; [
      {
        data = vim-sleuth;
        lazy = false;
      }

      mini-nvim
      snacks-nvim
      nvim-lspconfig
      (config.nvim-lib.neovimPlugins.schema-store-nvim.overrideAttrs { pname = "SchemaStore.nvim"; })
      modicator-nvim
      nvim-hlslens
      quicker-nvim
      plenary-nvim
      (config.nvim-lib.neovimPlugins.tiny-code-action-nvim.overrideAttrs {
        pname = "tiny-code-action.nvim";
      })
      (config.nvim-lib.neovimPlugins.tiny-inline-diagnostic-nvim.overrideAttrs {
        pname = "tiny-inline-diagnostic.nvim";
      })

      blink-cmp
      colorful-menu-nvim
      lualine-nvim
      gitsigns-nvim
      codediff-nvim
      which-key-nvim
      fidget-nvim
      conform-nvim
      nvim-treesitter-textobjects
      nvim-treesitter.withAllGrammars

      (config.nvim-lib.neovimPlugins.markdown-plus-nvim.overrideAttrs { pname = "markdown-plus.nvim"; })
      render-markdown-nvim

      (config.nvim-lib.neovimPlugins.auto-dark-mode-nvim.overrideAttrs { pname = "auto-dark-mode.nvim"; })
    ];
  };

  config.specMods = { ... }: {
    options.runtimePkgs = lib.mkOption {
      type = lib.types.listOf wlib.types.stringable;
      default = [ ];
    };
  };

  config.runtimePkgs = config.specCollect (acc: v: acc ++ (v.runtimePkgs or [ ])) [ ];

  options.settings.cats = lib.mkOption {
    readOnly = true;
    type = lib.types.attrsOf lib.types.bool;
    default = builtins.mapAttrs (_: v: v.enable) config.specs;
  };

  options.nvim-lib.pluginsFromPrefix = lib.mkOption {
    type = lib.types.raw;
    readOnly = true;
    default =
      prefix: inputs:
      lib.pipe inputs [
        builtins.attrNames
        (builtins.filter (s: lib.hasPrefix prefix s))
        (map (
          input:
          let
            name = lib.removePrefix prefix input;
          in
          {
            inherit name;
            value = config.nvim-lib.mkPlugin name inputs.${input};
          }
        ))
        builtins.listToAttrs
      ];
  };
}
