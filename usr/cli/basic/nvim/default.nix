{ enableExtendedCLI }: # local args
{ pkgs, config, lib, ... }:let
  npinsed = import <npins> {input=./sources.json;};
in {
  #MC Plugins with customizations:
  imports = [
    ./fold.nix
    ./blink-cmp
    (lib.modules.importApply ./vim-mark {
      mark-src = npinsed.vim-mark;
      ingo-src = npinsed.vim-ingo-library;
    })
    (lib.modules.importApply ./nvim-treesitter.nix {
      d2-src = npinsed.tree-sitter-d2;
      veryl-src = npinsed.tree-sitter-veryl;
      merman-src = npinsed.merman;
    })
    ./leap-nvim.nix
    ./git-wip.nix
    ./rich-paste.nix
    (lib.modules.importApply ./outline-nvim.nix {src = npinsed.outline-treesitter-provider;})
    (lib.modules.importApply ./gitsigns {src = npinsed.gitsigns;})
    ./color-scheme.nix
    (lib.modules.importApply ./hbac-nvim.nix {src = npinsed.hbac;})
    ./mini
    ./vim-easy-align.nix
    ./windows
    ./venn-nvim.nix
    ./snacks
    ./which-key.nix
    ./auto-session.nix
    ./nvim-treesitter-context.nix
    ./treesitter-injections
    ./lz-n
    ./todo-comments.nix
    ./conform.nix
  ] ++ lib.optionals enableExtendedCLI [
    ./lspconfig
    ./rustowl.nix
  ];

  home.shellAliases.view = "nvim -R";
  #MC Set nvim as manpager.
  #MC see nvim `:h :Man`.
  #MC nvim manpage huge mange is SLOW! E.g. man configuration.nix.
  home.shellAliases.nman = "env MANPAGER='nvim +Man!' man";

  programs.neovim = {
    enable = true;
    withPython3 = false;
    withRuby = false;
    # Set environment variable EDITOR to nvim.
    # Per zshzle(1), when EDITOR or VISUAL contains "vi" at shell startup,
    # zsh links "main" to "viins" instead of "emacs".
    # This prevents a keymap race with zsh-vi-mode:
    # that plugin defers initialization to the first precmd hook,
    # then switches main→viins and resets all vi bindings — overwriting Forge's '^M' → 'forge-accept-line'.
    # With EDITOR=nvim, main is viins from startup,
    # so Forge's bindkey targets the right keymap immediately and survives.
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;
    vimdiffAlias = true;

    #MC Plugins without customizations:
    plugins = with pkgs.vimPlugins; [
      vim-fugitive
      vim-nix
    ];

    initLua = /*lua*/ ''
      -- Ctrl-U/Ctrl-D scroll half the window and move the cursor by the same number
      -- of buffer lines, generally preserving its screen row. These mappings instead
      -- feed Ctrl-Y/Ctrl-E with a third of the window height, preserving the cursor's
      -- text line until it must move to stay visible; a count repeats thirds. The keys
      -- are fed directly because an <expr> mapping prepends the typed count to its own.
      vim.keymap.set('n', '<S-Up>', function()
        local lines = vim.v.count1 * math.ceil(vim.fn.winheight(0) / 3)
        vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(lines .. '<C-y>', true, false, true), 'n', false)
      end)
      vim.keymap.set('n', '<S-Down>', function()
        local lines = vim.v.count1 * math.ceil(vim.fn.winheight(0) / 3)
        vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(lines .. '<C-e>', true, false, true), 'n', false)
      end)
    '';

    #MC Vim config
    extraConfig = /*vim*/ ''
      " vim
      nnoremap <F3> :nohlsearch<CR>
      "" Show line number
      set number
      "" Always show the signcolumn, otherwise it would shift the text each time
      "" diagnostics appear/become resolved
      set signcolumn=number
      "" indent
      """ On pressing tab, insert spaces
      set expandtab
      set tabstop=2
      set shiftwidth=2
      """ no markdown recommended indent style (recommended shiftwidth=4)
      let g:markdown_recommended_style = 0
      """ line wrap with ident
      set breakindent

      """ mouse support " select by pressing shift key!
      set mouse=a
      "" Preview
      nnoremap <leader>[ :pc<CR>
      "" highlight unwanted whitespace
      set list
      set listchars=tab:>-,trail:-
      "" wrap line
      """ https://stackoverflow.com/questions/248102/is-there-any-command-to-toggle-enable-auto-text-wrapping
      :function ToggleWrap()
      : if (&wrap == 1)
      :   set nowrap
      : else
      :   set wrap
      : endif
      :endfunction
      nnoremap <F9> :call ToggleWrap()<CR>
      set updatetime=400
      "" highlight current line
      set cursorlineopt=number
      augroup CursorLine
        au!
        au VimEnter,WinEnter,BufWinEnter * setlocal cursorline
        au WinLeave * setlocal nocursorline
      augroup END

      " filetype
      augroup filetype
          " detect LLVM IR file
          au! BufRead,BufNewFile *.ll     set filetype=llvm
          " cpp " from gem5
          au! BufRead,BufNewFile *.hh.inc,*.cc.inc set filetype=cpp
          " d2
          au! BufRead,BufNewFile *.d2 set filetype=d2
          au! FileType d2 setlocal commentstring=#\ %s
      augroup END

      " set terminal title
      "" https://stackoverflow.com/questions/15123477/tmux-tabs-with-name-of-file-open-in-vim
      autocmd BufEnter * let &titlestring = expand("%:p:h:t") . "/" . expand("%:t")
      set title

      nnoremap <F10> :echo "hi<" . synIDattr(synID(line("."),col("."),1),"name") . '> trans<'
      \ . synIDattr(synID(line("."),col("."),0),"name") . "> lo<"
      \ . synIDattr(synIDtrans(synID(line("."),col("."),1)),"name") . ">"<CR>

      " TODO: replace wildmenu with blink-cmp cmdline
      " wildmenu
      " see: https://github.com/neovim/neovim/pull/11001
      cnoremap <expr> <Up>    pumvisible() ? "\<Left>"  : "\<Up>"
      cnoremap <expr> <Down>  pumvisible() ? "\<Right>" : "\<Down>"
      cnoremap <expr> <Left>  pumvisible() ? "\<Up>"    : "\<Left>"
      cnoremap <expr> <Right> pumvisible() ? "\<Down>"  : "\<Right>"
    '';
  };

  home.file.vim-pack-dir = {
    target = ".config/nvim/pack-dir";
    # The `finalPackdir` variable is defined inside a `let ... in` expression,
    # within `config.programs.neovim.finalPackage`, making it inaccessible from outside.
    # To obtain the pack directory path, we replicate the logic that generates `finalPackdir`.
    # See <nixpkgs>/pkgs/applications/editors/neovim/wrapper.nix.
    source = pkgs.neovimUtils.packDir config.programs.neovim.finalPackage.packpathDirs;
  };
}
