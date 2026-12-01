-- References:
-- - https://github.com/joshmedeski/dotfiles/tree/main/.config/nvim/lua/plugins
--

local plugins = {
  -- UI
  {
    -- https://github.com/nvim-lualine/lualine.nvim
    'nvim-lualine/lualine.nvim',
    dependencies = { 'nvim-tree/nvim-web-devicons' },
    config = function()
      require('lualine').setup({
        options = {
          theme = 'auto',
          --component_separators = { left = '', right = ''},
          component_separators = { left = '│', right = '│'},
          --section_separators = { left = '', right = ''},
          section_separators = { left = '', right = ''},
        },
        sections = {
          lualine_a = {'mode'},
          lualine_b = {'lsp_status', 'diagnostics'},
          lualine_c = {'searchcount'},
          lualine_x = {'encoding', 'filetype', 'location', '%3p%%' },
          lualine_y = {},
          lualine_z = {}
        },
        inactive_sections = {
          lualine_a = {'mode'},
          lualine_b = {'diagnostics'},
          lualine_c = {},
          lualine_x = {'encoding', 'filetype', 'location', '%3p%%' },
          lualine_y = {},
          lualine_z = {}
        },
        extensions = {
          'nvim-tree', 'trouble',
        }
      })
    end,
  },
  {
    'crispgm/nvim-tabline',
    enabled = false,
    dependencies = { 'nvim-tree/nvim-web-devicons' }, -- optional
    opts = {
      show_index = false,           -- show tab index
      show_modify = true,          -- show buffer modification indicator
      show_icon = true,           -- show file extension icon
      fnamemodify = ':t',          -- file name modifier string
                                   -- can be a function to modify buffer name
      modify_indicator = '*',    -- modify indicator
      no_name = 'No name',         -- no name buffer name
      brackets = { '', '' },     -- file name brackets surrounding
      inactive_tab_max_length = 0  -- max length of inactive tab titles, 0 to ignore
    }
  },
  {
    'nanozuki/tabby.nvim',
    config = function()
      local api = require('tabby.module.api')
      local win_name = require('tabby.feature.win_name')

      local function interleave(array, separator)
        local result = {}
        for i, v in ipairs(array) do
          table.insert(result, v)
          if i < #array then
            table.insert(result, separator)
          end
        end
        return result
      end

      local function format_filename(filename, max_len)
        max_len = max_len or 20
        -- Extract the stem and extension:
        local stem, ext = filename:match("(.+)%.([^.]+)$")

        -- If there's no extension, treat the whole filename as the stem.
        if not stem then
          stem = filename
          ext = ""
        else
          ext = "." .. ext
        end

        -- If the stem exceeds the maximum length, truncate it and add ellipsis.
        if #stem > max_len then
          -- Ensure we have enough space for the ellipsis.
          local trunc_len = max_len - 1
          if trunc_len < 0 then trunc_len = 0 end
          stem = stem:sub(1, trunc_len) .. "…"
        end

        return stem .. ext
      end

      local function is_win_modified(win_id)
        if api.is_float_win(win_id) then
          return false
        end
        local bufid = vim.api.nvim_win_get_buf(win_id)
        if vim.bo[bufid].modified then
          return true
        end
        return false
      end

      local function get_win_name(win_id)
        local name = ''
        local win = vim.w[win_id]
        if api.is_float_win(win_id) then
          name = '[Floating]'
        -- if it's a trouble.vim sidebar
        elseif win.trouble ~= nil then
          name = '[Trouble]'
        -- NOTE add more plugins support here
        else
          name = win_name.get(win_id)
        end
        return name
      end

      local theme = {
        -- Also you can do this: fill = { fg='#f2e9de', bg='#907aa9', style='italic' }
        fill = 'TabLineFill',
        tab = 'TabLine',
        current_tab = 'TabLineSel',
        current_tab_sep = 'TabLineSelSep',
        win = 'TabLine',
        focused = 'TabLineFocused',
      }
      require('tabby').setup({
        line = function(line)
          local current_tab_wins = line.wins_in_tab(line.api.get_current_tab())
          return {
            line.tabs().foreach(function(tab)
              local wins = api.get_tab_wins(tab.id)
              local cur_win_id = api.get_tab_current_win(tab.id)
              local modified = is_win_modified(cur_win_id)
              return {
                {
                  '▎ ',
                  hl = tab.is_current() and theme.current_tab_sep or theme.tab,
                },
                --line.sep('▎ ', theme.sep, theme.sep),  -- don't use line.sep as it works like shit-get fg from the first group and bg from the second group, why the fuck not using one single group?
                --tab.number(),
                format_filename(get_win_name(cur_win_id)),
                modified and { '+', hl = tab.is_current() and theme.current_tab_sep or theme.tab },
                #wins > 1 and ' ◫',
                --' ',
                --tab.close_btn(''),
                tab.close_btn(' ✕'),
                ' ',
                hl = tab.is_current() and theme.current_tab or theme.tab,
                --margin = ' ',
              }
            end),
            line.spacer(),
            #current_tab_wins.wins > 1 and interleave(
              current_tab_wins.foreach(function(win)
                return {
                  ' ',
                  {
                    format_filename(get_win_name(win.id)),
                    is_win_modified(win.id) and '+',
                    hl = win.is_current() and theme.focused or theme.win,
                  },
                  ' ',
                  --margin = ' ',
                }
              end),
              { '|', hl = theme.win }
            ),
            --hl = theme.fill,
          }
        end,
        -- option = {}, -- setup modules' option,
      })
    end,
  },
  {
    -- https://github.com/Bekaboo/dropbar.nvim
    'Bekaboo/dropbar.nvim',  -- The symbol breadcrumb plugin
    enabled = false,
    config = function()
      local sources = require('dropbar.sources')
      local utils = require('dropbar.utils')
      local default_opts = require('dropbar.configs').opts

      local excluded_ft = {
        lua = true
      }
      require('dropbar').setup({
        bar = {
          enable = function(buf, win, info)
            if excluded_ft[vim.bo[buf].ft] then
              return false
            end
            return default_opts.bar.enable(buf, win, info)
          end,
          sources = function(buf, _)
            local ft = vim.bo[buf].ft
            if ft == 'markdown' then
              return {
                sources.markdown
              }
            end
            if vim.bo[buf].buftype == 'terminal' then
              return {
                sources.terminal,
              }
            end
            -- for regular files, sources.path is excluded
            return {
              utils.source.fallback({
                sources.lsp,
                sources.treesitter,
              }),
            }
          end,
        },
      })

      local dropbar_api = require('dropbar.api')
      vim.keymap.set('n', '<Leader>;', dropbar_api.pick, { desc = 'Pick symbols in winbar' })
      vim.keymap.set('n', '[;', dropbar_api.goto_context_start, { desc = 'Go to start of current context' })
      vim.keymap.set('n', '];', dropbar_api.select_next_context, { desc = 'Select next context' })
    end
  },
  {
    -- https://github.com/folke/trouble.nvim
    "folke/trouble.nvim",
    opts = {
      modes = {
        symbols = {
          desc = "document symbols",
          mode = "lsp_document_symbols",
          focus = false,
          win = { position = "right" },
          filter = {
            -- remove Package since luals uses it for control flow structures
            ["not"] = { ft = "lua", kind = "Package" },
            any = {
              -- all symbol kinds for help / markdown files
              ft = { "help", "markdown" },
              -- default set of symbol kinds
              kind = {
                "Class",
                "Constructor",
                "Enum",
                --"Field",
                "Function",
                "Interface",
                "Method",
                "Module",
                "Namespace",
                --"Package",
                --"Property",
                "Struct",
                "Trait",
              },
            },
          },
        },
      }
    },
    cmd = "Trouble",
    keys = {
      {
        "<leader>bd",
        "<cmd>Trouble diagnostics toggle<cr>",
        desc = "Diagnostics (Trouble)",
      },
      {
        "<leader>bD",
        "<cmd>Trouble diagnostics toggle filter.buf=0<cr>",
        desc = "Buffer Diagnostics (Trouble)",
      },
      {
        "<leader>bs",
        "<cmd>Trouble symbols toggle focus=false<cr>",
        desc = "Symbols (Trouble)",
      },
    },
  },
  { 'romainl/vim-qf' },

  -- Editing
  {
    'machakann/vim-sandwich',
    config = function()
      vim.cmd([[
        " sandwich
        let g:sandwich_no_default_key_mappings = 1
        "
        " add
        nmap <leader>sa <Plug>(sandwich-add)
        xmap <leader>sa <Plug>(sandwich-add)
        omap <leader>sa <Plug>(sandwich-add)
        "
        " delete
        nmap <leader>sd <Plug>(sandwich-delete)
        xmap <leader>sd <Plug>(sandwich-delete)
        nmap <leader>sdb <Plug>(sandwich-delete-auto)
        "
        " replace
        nmap <leader>sr <Plug>(sandwich-replace)
        xmap <leader>sr <Plug>(sandwich-replace)
        nmap <leader>srb <Plug>(sandwich-replace-auto)
      ]])
    end,
  },
  {
    -- consider replace vim-sandwich with this one
    -- https://github.com/kylechui/nvim-surround
    "kylechui/nvim-surround",
    enabled = false,
    version = "^3.0.0", -- Use for stability; omit to use `main` branch for the latest features
    event = "VeryLazy",
    config = function()
      require('nvim-surround').setup({
          -- Configuration here, or leave empty to use defaults
      })
    end
  },
  { 'tpope/vim-repeat' },
  {
    -- write files as root. `:w !sudo tee %` can't work in nvim: shell commands
    -- run without a controlling tty, so sudo has nowhere to ask for the password
    'lambdalisue/vim-suda',
    cmd = { 'SudaRead', 'SudaWrite' },
    keys = {
      { '<leader>W', '<cmd>SudaWrite<cr>', desc = 'Write file as root (sudo)' },
    },
  },
  { 'wellle/targets.vim' },
  { 'editorconfig/editorconfig-vim' },
  -- https://github.com/MagicDuck/grug-far.nvim
  -- https://github.com/j-hui/fidget.nvim

  -- Navigation
    -- https://github.com/folke/flash.nvim
  -- "Plug 'easymotion/vim-easymotion'
  -- https://github.com/justinmk/vim-sneak
  -- https://github.com/ggandor/leap.nvim

  -- File explorer
  -- alternative: https://github.com/echasnovski/mini.files
  {
    -- https://github.com/nvim-tree/nvim-tree.lua
    'nvim-tree/nvim-tree.lua',
    dependencies = {
      'nvim-tree/nvim-web-devicons',
    },
    init = function()
      vim.g.loaded_netrw = 1
      vim.g.loaded_netrwPlugin = 1
    end,
    config = function()
      require('nvim-tree').setup({
        sort = {
          sorter = 'case_sensitive',
        },
        view = {
          width = 30,
        },
        renderer = {
          group_empty = true,
        },
        filters = {
          dotfiles = true,
        },
        git = {
          enable = false,
        },
        -- 打开目录时改由 tree_in_place 接管(netrw 式:目录树占据当前窗口,
        -- 回车用文件替换它,<C-o> 回到目录树);nvim-tree 自带的接管会把目录
        -- buffer 改名后抹掉,<C-o> 无处可回。<leader>e 侧边栏回车后保持打开。
        hijack_directories = {
          enable = false,
        },
      })
      require('tree_in_place').setup()

      local map = function(mode, keys, func, desc)
        vim.keymap.set(mode, keys, func, { noremap = true, silent = true, desc = '🔭 ' .. desc })
      end
      -- e = explorer;<leader>f 是当前 buffer 搜索,<leader>t 是标签页前缀,都已占用。
      -- 在目录树里按:关闭;在文件里按:打开或聚焦目录树,光标定位到当前文件。
      -- 侧边栏打开文件后保持打开,所以不用 toggle(toggle 会在文件里把它关掉)
      map('n', '<leader>e', function()
        if vim.bo.filetype == 'NvimTree' then
          vim.cmd.NvimTreeClose()
        else
          vim.cmd.NvimTreeFindFile()
        end
      end, 'Focus Tree on current file / close it')
    end,

  },

  -- Text rendering
  {
    -- main 分支是完全重写的版本, master 分支已冻结且不兼容 nvim 0.12;
    -- 编译 parser 需要 tree-sitter CLI (brew install tree-sitter-cli)
    'nvim-treesitter/nvim-treesitter',
    branch = 'main',
    lazy = false,
    build = ':TSUpdate',
    config = function()
      require('nvim-treesitter').install({
        'comment', "lua", "vim", "vimdoc", "markdown", "markdown_inline",
        "go", "python", "javascript", 'typescript', 'tsx',
      })
      -- main 分支不再自动开启高亮: 有 parser 的 filetype 都启用 treesitter 高亮
      vim.api.nvim_create_autocmd('FileType', {
        group = vim.api.nvim_create_augroup('treesitter_highlight', { clear = true }),
        callback = function(args)
          local lang = vim.treesitter.language.get_lang(args.match)
          if lang and vim.treesitter.language.add(lang) then
            vim.treesitter.start(args.buf, lang)
            -- treesitter 折叠 (window-local, 同 :setlocal); 没有 folds query 的语言
            -- (如 vimdoc) 保留 nvimrc 里全局的 foldmethod=indent 兜底
            if vim.treesitter.query.get(lang, 'folds') then
              vim.wo[0][0].foldmethod = 'expr'
              vim.wo[0][0].foldexpr = 'v:lua.vim.treesitter.foldexpr()'
            end
          end
        end,
      })
    end,
  },
  {
    -- NOTE: use either this one or dropbar, depending on your preference for winbar
    'nvim-treesitter/nvim-treesitter-context',
    enabled = true,
    --event = 'BufReadPost',
    dependencies = { 'nvim-treesitter/nvim-treesitter' },
    config = function()
      require'treesitter-context'.setup{
        enable = true,
        multiwindow = false, -- Enable multiwindow support.
        max_lines = 0, -- How many lines the window should span. Values <= 0 mean no limit.
        min_window_height = 0, -- Minimum editor window height to enable context. Values <= 0 mean no limit.
        line_numbers = true,
        multiline_threshold = 20, -- Maximum number of lines to show for a single context
        trim_scope = 'outer', -- Which context lines to discard if `max_lines` is exceeded. Choices: 'inner', 'outer'
        mode = 'cursor',  -- Line used to calculate context. Choices: 'cursor', 'topline'
        -- Separator between context and content. Should be a single character string, like '-'.
        -- When separator is set, the context will only show up when there are at least 2 lines above cursorline.
        separator = nil,
        zindex = 20, -- The Z-index of the context window
        on_attach = nil, -- (fun(buf: integer): boolean) return false to disable attaching
      }
    end,
  },
  {
    -- https://github.com/folke/todo-comments.nvim
    'folke/todo-comments.nvim',
    main = "todo-comments",
    dependencies = {
      'nvim-lua/plenary.nvim',
      'nvim-treesitter/nvim-treesitter',
    },
    opts = {},
  },
  -- alternative: https://github.com/HiPhish/rainbow-delimiters.nvim
  { 'junegunn/rainbow_parentheses.vim' },
  { 'dominikduda/vim_current_word' },
  { 'ntpeters/vim-better-whitespace' },
  {
    "folke/snacks.nvim",
    enabled = true,
    opts = {
      -- works better than indent-blankline.nvim
      ---@module 'snacks'
      ---@type snacks.indent.Config
      indent = {
        indent = {
          -- only show the guide for scope, make the UI clearer
          enabled = false,
          -- use the same char as indent-blankline uses, which shift the guide a little left, this is the only good thing that plugin has
          char = '▎',
          priority = 1000,
        },
        scope = {
          char = '▎',
          priority = 1000,
        },
        animate = { enabled = false },
      },
      notifier = {
        enabled = true,
        top_down = false,
      },
      --quickfile = { enabled = true },
    },
  },
  {
    -- https://github.com/lukas-reineke/indent-blankline.nvim
    -- configuration is complex, scope works bad for lua and easily stops when switching windows
    'lukas-reineke/indent-blankline.nvim',
    enabled = false,
    main = "ibl",
    opts = {
      scope = {
        enabled = true,
        show_start = false,
        show_end = false,
      },
    },
  },
  -- https://github.com/luukvbaal/statuscol.nvim (fold/unfold chevrons)

  -- Fuzzy finder
  -- alternative: https://github.com/folke/snacks.nvim/blob/main/docs/picker.md
  {
    'nvim-telescope/telescope.nvim',
    dependencies = {
      'nvim-lua/plenary.nvim',
    },
    config = function()
      require("telescope").setup({
        pickers = {
          colorscheme = {
            enable_preview = true
          }
        }
      })

      local builtin = require('telescope.builtin')
      local map = function(mode, keys, func, desc)
        vim.keymap.set(mode, keys, func, { noremap = true, silent = true, desc = '🔭 ' .. desc })
      end

      -- NOTE c-/ works for iTerm, c-_ works for tmux in iTerm
      map('n', '<C-/>', '<cmd>Telescope find_files<cr>', 'Find files')
      map('n', '<C-_>', '<cmd>Telescope find_files<cr>', 'Find files')
      map('n', '<C-f>', '<cmd>Telescope current_buffer_fuzzy_find<cr>', 'Find string in current buffer')
      map('n', '<C-t>', '<cmd>Telescope<cr>', 'Telescope pickers')

      -- Text search

      map('n', '<C-\\>', builtin.live_grep, 'Live grep string')

      map('n', '<leader>F', builtin.grep_string, '[F]ind string globally')
      map('x', '<leader>F', function()
        local text = require('utils').get_visual_selection()
        builtin.grep_string({ default_text = text })
      end, '[F]ind string')

      map('n', '<leader>f', builtin.current_buffer_fuzzy_find, '[F]ind string in current buffer')
      map('x', '<leader>f', function()
        local text = require('utils').get_visual_selection()
        builtin.current_buffer_fuzzy_find({ default_text = text })
      end, '[F]ind string in current buffer')
    end,
  },

  -- Additional panels
  -- https://github.com/hedyhli/outline.nvim
}

return plugins
