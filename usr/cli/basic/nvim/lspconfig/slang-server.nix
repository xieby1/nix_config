# Verilog / SystemVerilog: slang_server is the default for navigating elaborated RTL.
# Server       | Distinguishing features                                      | Maintenance as of Dec 2026
# ------------ | ------------------------------------------------------------ | --------------------------
# slang_server | Instance-specific widths/parameters, references, completion  | v0.3.1 Oct 2026; feature work in Dec
# verible      | Formatting, lint fixes; cross-file navigation via filelist   | Formatter/linter updates Nov 2026
# veridian     | Completion/navigation with Verible, Verilator or Slang tools | Last commit Nov 2025
# svlangserver | Port definitions, hierarchy, Icarus or Verilator lint        | npm release May 2022; last commit Nov 2025
# svls         | Editor diagnostics using the project's svlint rules          | v0.2.14 Nov 2025; dependency updates Nov 2026
# hdl_checker  | Mixed VHDL/Verilog dependencies and ModelSim diagnostics     | v0.7.5 Sep 2026; previous release in 2021
{ pkgs, ... }: {
  programs.neovim = {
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
}
