# See COMPARISON.md for the Verilog and SystemVerilog language server comparison.
{ pkgs, ... }: {
  nixpkgs.overlays = [
    (final: prev: {
      slang-server = prev.slang-server.overrideAttrs (old: {
        # In v0.3.1, saving an unchanged RTL file in a large design resent 169,262 warnings
        # in 990 LSP notifications. Send the initial list, then only changed lists per file.
        # Keep upstream's fix for clearing a file's last warning: https://github.com/hudson-trading/slang-server/pull/341
        patches = (old.patches or []) ++ [ ./deduplicate-diagnostics.patch ];
      });
    })
  ];
  cachix_packages = [ pkgs.slang-server ];
  programs.neovim = {
    plugins = [ pkgs.vimPlugins.slang-server-nvim ];
    extraPackages = [ pkgs.slang-server ];
    initLua = /* lua */ ''
      do
        -- Check once per client; weak keys let Lua discard entries after clients stop.
        local checked = setmetatable({}, { __mode = 'k' })
        -- Wait for attach so the server is ready and its workspace root is known.
        vim.api.nvim_create_autocmd('LspAttach', {
          group = vim.api.nvim_create_augroup('SlangAutoConfigure', { clear = true }),
          callback = function(ev)
            local client = vim.lsp.get_client_by_id(ev.data.client_id)
            if not client or client.name ~= 'slang_server' or not client.root_dir or checked[client] then return end
            checked[client] = true -- Other buffers may attach before the command writes the file.
            local path = vim.fs.joinpath(client.root_dir, '.slang', 'server.json')
            -- Generate a config only if it is missing; leave existing files and symlinks alone.
            local stat, err, code = vim.uv.fs_lstat(path)
            if stat then return end
            if code ~= 'ENOENT' then
              vim.notify(err, vim.log.levels.WARN)
              return
            end
            client:exec_cmd({ command = 'slang.autoConfigure', title = 'Auto-configure' }, { bufnr = ev.buf }, function(failure)
              if failure then vim.notify('slang.autoConfigure: ' .. failure.message, vim.log.levels.WARN) end
            end)
          end,
        })
        vim.lsp.enable('slang_server')
      end
    '';
  };
  programs.git.ignores = [ ".slang/" ];
}
