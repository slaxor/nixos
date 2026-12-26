{ pkgs, ... }:
{
  programs.nixvim = {
    plugins = {
      bacon = {
        enable = true;
        settings = {
          quickfix = {
            enabled = false;
            event_trigger = true;
          };
        };
      };
      blink-ripgrep.enable = true;
      ccc.enable = true;
      colorizer = {
        enable = true;
        settings = {
          filetypes = [ "*" ];
          user_default_options = {
            css = true;
            tailwind = "lsp";
            mode = "background";
          };
        };
      };
      conform-nvim.settings = {
        formatters_by_ft = {
          go = [
            "gofumpt"
            "goimports"
          ];
          lua = [ "stylua" ];
          typst = [ "typstyle" ];
        };
        extraPackages = with pkgs; [
          gofumpt
          gotools
          nixfmt
          shfmt
          stylua
        ];
      };
      dap.enable = true;
      dap-disasm.enable = true;
      dap-go.enable = true;
      dap-lldb.enable = true;
      dap-python.enable = true;
      dap-rr.enable = true;
      dap-ui.enable = true;
      dap-view.enable = true;
      dap-virtual-text.enable = true;
      debugprint.enable = true;
      devdocs.enable = true;
      diffview.enable = true;
      emmet.enable = true;
      glow.enable = true;
      helm.enable = true;
      hex.enable = true;
      lf.enable = true;
      lsp.servers = {
        efm.enable = true;
        gopls.enable = true;
        helm_ls.enable = true;
        lua_ls = {
          enable = true;
          settings = {
            runtime.version = "LuaJIT";
            diagnostics.globals = [ "vim" ];
            workspace = {
              checkThirdParty = false;
              library.__raw = ''vim.api.nvim_get_runtime_file("", true)'';
            };
          };
        };
        marksman.enable = true;
        pyright.enable = true;
      };
      markdown-preview.enable = true;
      otter.enable = true;
      # qmk-nvim.enable = true;
      typst-preview.enable = true;
      typst-vim.enable = true;
      vim-css-color.enable = true;
    };

    extraPlugins = [ pkgs.vimPlugins.qmk-nvim ];
  };
}
