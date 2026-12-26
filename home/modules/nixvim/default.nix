{ lib, pkgs, ... }:
let
  e = pkgs.writeShellApplication {
    name = "e";
    runtimeInputs = [ pkgs.coreutils ];
    text = builtins.readFile ./bin/e.sh;
  };
  nixvim = builtins.getFlake "github:nix-community/nixvim/073d2ee99c5de9550b2b9ee597abf9dd7eadefca";
  # nixvim = builtins.getFlake "github:nix-community/nixvim";
  # nixvim = builtins.getFlake "github:nix-community/nixvim/e9fbbd56eab78751ba4c166c31a1667042528ced";
  nvim-spell-de-utf8-dictionary = builtins.fetchurl {
    url = "https://ftp.nluug.nl/pub/vim/runtime/spell/de.utf-8.spl";
    sha256 = "sha256:1ld3hgv1kpdrl4fjc1wwxgk4v74k8lmbkpi1x7dnr19rldz11ivk";
  };
  nvim-spell-de-utf8-suggestions = builtins.fetchurl {
    url = "https://ftp.nluug.nl/pub/vim/runtime/spell/de.utf-8.sug";
    sha256 = "sha256:0j592ibsias7prm1r3dsz7la04ss5bmsba6l1kv9xn3353wyrl0k";
  };
  nvim-spell-en-utf8-dictionary = builtins.fetchurl {
    url = "https://ftp.nluug.nl/pub/vim/runtime/spell/en.utf-8.spl";
    sha256 = "sha256:0w1h9lw2c52is553r8yh5qzyc9dbbraa57w9q0r9v8xn974vvjpy";
  };
  nvim-spell-en-utf8-suggestions = builtins.fetchurl {
    url = "https://ftp.nluug.nl/pub/vim/runtime/spell/en.utf-8.spl";
    sha256 = "sha256:0w1h9lw2c52is553r8yh5qzyc9dbbraa57w9q0r9v8xn974vvjpy";
  };
  insert-abbrevs = {
    "teh" = "the";
    "recieve" = "receive";
    "mfg" = "Mit freundlichen Grüßen";
    "8<" = "-----------8<-----------8<-----------8<-----------";
    ">8" = "----------->8----------->8----------->8-----------";
    "\..." = "…";
    "retrun" = "return";
    "retunr" = "return";
  };

  abolishes = [
    "{despa,sepa}rat{e,es,ed,ing} {despe,sepa}rat{}"
    "anomol{y,ies} anomal{}"
  ];
in
{
  imports = [ nixvim.homeModules.nixvim ];
  home.packages = [ e ];
  programs.nixvim = {
    enable = true;
    nixpkgs.pkgs = pkgs;
    colorschemes.ayu.enable = true;
    colorschemes.kanagawa.enable = true;
    defaultEditor = true;
    luaLoader.enable = true;
    viAlias = true;
    vimAlias = true;
    vimdiffAlias = true;
    diagnostic.settings = {
      virtual_text = true;
      severity_sort = true;
    };
    keymaps =
      lib.mapAttrsToList (lhs: rhs: {
        mode = "ia";
        key = lhs;
        action = rhs;
      }) insert-abbrevs
      ++ [
        {
          mode = "n";
          key = "<leader>p";
          action = "<cmd>lua InsertPassword()<cr>";
          options = {
            silent = true;
            desc = "insert a random string";
          };
        }
        {
          mode = "n";
          key = "<leader>c";
          action = "/<<<<<<< \\_.\\{-}=======\\_.\\{-}>>>>>>>.*/<CR>";
          options.desc = "show git conflicts";
        }
        {
          mode = "n";
          key = "<leader>sd";
          action = ":w !diff -y --ignore-all-space --suppress-common-lines % -<CR>";
          options.desc = "show unsaved";
        }
        {
          mode = "n";
          key = "<c-down>";
          action = "]egv";
          options.desc = "";
        }
        {
          mode = "n";
          key = "<c-up>";
          action = "[egv";
          options.desc = "";
        }
        {
          mode = "n";
          key = "=";
          action = "toggle_word";
          options.desc = "toggle booleans";
        }
        {
          mode = "n";
          key = "<A-f>";
          # action = "<cmd>Lf<cr>";
          action = "<cmd>Yazi cwd<cr>";
          options.desc = "file browser";
        }
        {
          mode = [
            "i"
            "n"
            "v"
          ];
          key = "<A-c>";
          action.__raw = ''require("slaxor.keymaps").comment_toggle'';
          options.desc = "toggle comment and move down";
        }
        {
          mode = "n";
          key = "<A-S-w>";
          action = ":bd!<cr>";
          options.desc = "force delete buffer";
        }
        {
          mode = "n";
          key = "<A-w>";
          action = ":bd<cr>";
          options.desc = "delete buffer";
        }
        {
          mode = "n";
          key = "<A-Left>";
          action = ":bp<cr>";
          options.desc = "buffer previous";
        }
        {
          mode = "n";
          key = "<A-Right>";
          action = ":bn<cr>";
          options.desc = "buffer next";
        }
        {
          mode = "n";
          key = "<A-Up>";
          action = "<cmd>m .-2<cr>==";
          options = {
            silent = true;
            desc = "move line up";
          };
        }
        {
          mode = "n";
          key = "<A-Down>";
          action = "<cmd>m .+1<cr>==";
          options = {
            silent = true;
            desc = "move line down";
          };
        }
        {
          mode = "v";
          key = "<A-Up>";
          action = ":m '<-2<cr>gv=gv";
          options.desc = "move text up";
        }
        {
          mode = "v";
          key = "<A-Down>";
          action = ":m '>+1<cr>gv=gv";
          options.desc = "move text down";
        }
        {
          mode = [
            "i"
            "s"
          ];
          key = "<Tab>";
          action.__raw = ''require("slaxor.keymaps").tab_expand'';
          options.desc = "snippet expand/jump or tab";
        }
        {
          mode = [
            "i"
            "s"
          ];
          key = "<S-Tab>";
          action.__raw = ''require("slaxor.keymaps").tab_jump_back'';
          options.desc = "snippet jump back or shift-tab";
        }
        {
          mode = [
            "n"
            "x"
          ];
          key = "<leader>ma";
          action = "function() mc.matchAddCursor(1) end";
          options.desc = "force delete buffer";
        }
      ];

    globals = {
      mapleader = ",";
      have_nerd_font = true;
    };

    opts = {
      expandtab = true;
      shiftwidth = 2;
      tabstop = 2;
      softtabstop = 2;
      foldmethod = "expr";
      foldexpr = "v:lua.vim.treesitter.foldexpr()";
      foldlevelstart = 99;
      termguicolors = true;
    };
    plugins = {
      # diagram.enable = true;
      # multicursor-nvim.enable = true;
      # origami.enable = true;
      abolish.enable = true;
      barbar.enable = true;
      bufdelete.enable = true;
      cmp = {
        enable = true;
        settings = {
          mapping = {
            "<C-n>" = "cmp.mapping.select_next_item()";
            "<C-p>" = "cmp.mapping.select_prev_item()";
            "<CR>" = "cmp.mapping.confirm({ select = false })";
            "<C-e>" = "cmp.mapping.abort()";
            "<C-Space>" = "cmp.mapping.complete()";
            "<C-f>" = "cmp.mapping.scroll_docs(4)";
            "<C-b>" = "cmp.mapping.scroll_docs(-4)";
          };
          snippet.expand = ''function(args) require("luasnip").lsp_expand(args.body) end'';
          sources = [
            { name = "nvim_lsp"; }
            { name = "luasnip"; }
          ];
        };
      };
      comment = {
        enable = true;
        settings.pre_hook = ''
          require("ts_context_commentstring.integrations.comment_nvim").create_pre_hook()
        '';
      };
      commentary.enable = true;
      conform-nvim = {
        enable = true;
        # autoInstall = true;
        # autoLoad = true;
        # lazyLoad = true;
        settings = {
          format_on_save = {
            timeout_ms = 1000;
            lsp_format = "fallback";
          };
          formatters_by_ft = {
            nix = [ "nixfmt" ];
            sh = [ "shfmt" ];
            just = [ "just" ]; # just --fmt
          };
        };
      };
      direnv.enable = true;
      fidget.enable = true;
      fzf-lua.enable = true;
      just.enable = true;
      lsp = {
        enable = true;
        servers = {
          bashls.enable = true;
          nil_ls = {
            enable = true;
            # autoEvalInputs = true;
            # autostart
            # extraOptions
            # rootMarker
            settings = {
              nix.flake.autoArchive = true;
              formatting.command = [ (lib.getExe pkgs.nixfmt) ];
            };
          };
          yamlls.enable = true;
        };
        keymaps.lspBuf = {
          gd = "definition";
          gD = "declaration";
        };
      };
      lualine.enable = true;
      luasnip = {
        enable = true;
        fromSnipmate = [ { paths = ./nvim/snippets; } ];
      };
      toggleterm.enable = true;
      treesitter = {
        enable = true;
        settings.highlight.enable = true;
        grammarPackages = with pkgs.vimPlugins.nvim-treesitter.builtGrammars; [
          awk
          bash
          c
          caddy
          cmake
          comment
          css
          csv
          desktop
          devicetree
          diff
          disassembly
          git_config
          gitattributes
          gitcommit
          gitignore
          gnuplot
          go
          gomod
          gosum
          gotmpl
          gowork
          gpg
          helm
          html
          http
          ini
          javascript
          jq
          json
          just
          llvm
          lua
          luadoc
          make
          markdown
          markdown_inline
          mermaid
          # muttrc
          nasm
          nix
          objdump
          passwd
          pem
          printf
          pug
          readline
          regex
          ruby
          rust
          slint
          sql
          ssh_config
          starlark
          strace
          sway
          terraform
          # tmux
          toml
          typescript
          typst
          udev
          vim
          vimdoc
          yaml
        ];
      };
      ts-context-commentstring = {
        enable = true;
        settings.enable_autocmd = false;
      };
      web-devicons.enable = true;
      yazi.enable = true;
    };

    extraPlugins = with pkgs.vimPlugins; [
      SudoEdit-vim
      file-line
      vim-visual-increment
    ];

    extraConfigLua = ''
      require("slaxor")
      vim.filetype.add({
        pattern = {
          ["%.yaml%.tmpl$"]  = "yaml.gotexttmpl",
          ["%.json%.tmpl$"]  = "json.gotexttmpl",
          [".*/kube/config"] = "yaml",
          [".*kubeconfig"]   = "yaml",
        },
       })
       vim.api.nvim_create_autocmd("VimEnter", {
         once = true,
         callback = function()
           ${lib.concatMapStrings (a: "vim.cmd [[Abolish ${a}]]") abolishes}
         end,
       })
       vim.g.skip_ts_context_commentstring_module = true   -- speeds startup, skips legacy init'';

    extraFiles = {
      "after".source = ./nvim/after;
      "ftplugin".source = ./nvim/ftplugin;
      "lua/slaxor".source = ./nvim/lua/slaxor;
      "spell/de.utf-8.spl".source = nvim-spell-de-utf8-dictionary;
      "spell/de.utf-8.sug".source = nvim-spell-de-utf8-suggestions;
      "spell/en.utf-8.spl".source = nvim-spell-en-utf8-dictionary;
      "spell/en.utf-8.sug".source = nvim-spell-en-utf8-suggestions;
      "snippets".source = ./nvim/snippets;
    };
  };
}
