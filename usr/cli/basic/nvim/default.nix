{ enableExtendedCLI }: # local args
# TODO: niri like buffer width/height adjust
{ pkgs, config, lib, ... }:let
  npinsed = import <npins> {input=./sources.json;};
  my-neovim-unwrapped = pkgs.neovim-unwrapped.overrideAttrs (old: {
    patches = old.patches ++ [
      # [:terminal - enable folding #5682](https://github.com/neovim/neovim/issues/5682)
      ./enable-folding-in-terminal.patch
    ];
  });
in {
  cachix_packages = [ my-neovim-unwrapped ];

  #MC Plugins with customizations:
  imports = [
    ./fold.nix
    ./blink-cmp.nix
    (lib.modules.importApply ./vim-mark {
      mark-src = npinsed.vim-mark;
      ingo-src = npinsed.vim-ingo-library;
    })
    (lib.modules.importApply ./nvim-treesitter.nix {
      d2-src = npinsed.tree-sitter-d2;
      veryl-src = npinsed.tree-sitter-veryl;
      merman-src = npinsed.merman;
    })
    ./nvim-config-local.nix
    ./leap-nvim.nix
    ./git-wip.nix
    ./terminal.nix
    ./rich-paste.nix
    (lib.modules.importApply ./outline-nvim.nix {src = npinsed.outline-treesitter-provider;})
    (lib.modules.importApply ./gitsigns-nvim.nix {src = npinsed.gitsigns;})
    ./color-scheme.nix
    (lib.modules.importApply ./hbac-nvim.nix {src = npinsed.hbac;})
    ./winshift-nvim.nix
    ./smartyank-nvim.nix
    ./mini-nvim.nix
    ./vim-easy-align.nix
    ./close-windows.nix
    ./nvim-window-picker.nix
    # TODO: remove/replace vim-matchup, which make nvim very laggy when edit/view large markdown (1k sloc)
    # ./vim-matchup.nix
    ./nvim-nav.nix
    ./venn-nvim.nix
    ./snacks
    ./minuet-ai-nvim.nix
    ./auto-session.nix
    ./nvim-treesitter-context.nix
    ./treesitter-injections
    ./lz-n
    ./todo-comments.nix
    ./lualine.nix
    ./conform.nix
  ] ++ lib.optionals enableExtendedCLI [
    ./markdown-preview.nix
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
    package = my-neovim-unwrapped;
    viAlias = true;
    vimAlias = true;
    vimdiffAlias = true;

    #MC Plugins without customizations:
    plugins = with pkgs.vimPlugins; [
      vim-fugitive
      vim-nix
      vim-markdown-toc
      vim-commentary
      vim-surround
      otter-nvim
    ];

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

      " prevent resizing other windows when splitting/closing a window
      set noequalalways
      nnoremap <C-W><C-Left>  <C-W><Left>
      nnoremap <C-W><C-Right> <C-W><Right>
      nnoremap <C-W><C-Up>    <C-W><Up>
      nnoremap <C-W><C-Down>  <C-W><Down>

      " Browsers reserve Ctrl-W (closes the tab) in web terminals/SSH-in-browser,
      " so window commands are unreachable there. Add a parallel prefix whose keys
      " the browser does not grab; it expands to <C-w>.
      " MUST be `nmap` (recursive), not `nnoremap`: with noremap the key typed after
      " the expansion skips mapping lookup, so it reaches only built-in <C-w>v/s but
      " NOT plugin/user <C-w>x maps (nvim-window-picker <C-w>j, winshift <C-W>m).
      nmap <leader>w <C-w>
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
