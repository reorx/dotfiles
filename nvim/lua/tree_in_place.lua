-- Show nvim-tree in place of directory buffers, the way netrw does:
-- `nvim <dir>` and `:edit <dir>` show the tree in that window, <CR> on a file
-- replaces the tree, and <C-o> brings the tree back. The sidebar opened with
-- <leader>e is plain nvim-tree and is not affected.
--
-- nvim-tree's own directory hijack renames the directory buffer into the tree
-- buffer, which is wiped once a file replaces it, so the jumplist has nothing
-- to return to. Here the directory buffer keeps its name and stays in the
-- jumplist as the anchor; the tree is a separate buffer laid over it, and
-- switching between the two never records a jump.
--
-- Uses nvim-tree internals (core, view) the same way lib.open does, because
-- the public open API switches buffers with :buffer, which records a jump.
-- nvim/tests/nvim_tree.lua covers this behavior when nvim-tree is updated.

local M = {}

-- Buffer variable on an in-place tree buffer: the directory buffer under it.
local ANCHOR = 'tree_in_place_anchor'

local function anchor_of(treebuf)
  local dirbuf = vim.b[treebuf][ANCHOR]
  if dirbuf and vim.api.nvim_buf_is_valid(dirbuf) then
    return dirbuf
  end
end

-- Make nvim-tree forget the in-place tree before its buffer is wiped;
-- otherwise its BufWipeout handler moves the next buffer into a split.
local function release(treebuf)
  local view = require('nvim-tree.view')
  if view.get_bufnr() == treebuf then
    view.abandon_current_window()
  end
end

local function switch_silently(buf)
  vim.cmd(('noautocmd keepjumps keepalt buffer %d'):format(buf))
end

-- Put the directory buffer back in the tree's window; the tree is wiped.
local function fold(treebuf, win)
  local dirbuf = anchor_of(treebuf)
  release(treebuf)
  vim.api.nvim_win_call(win, function() switch_silently(dirbuf) end)
  return dirbuf
end

local show

local function open(treebuf)
  local api = require('nvim-tree.api')
  local node = api.tree.get_node_under_cursor()
  -- Directories expand and collapse as usual.
  if not node or node.nodes or node.name == '..' or not anchor_of(treebuf) then
    api.node.open.edit()
    return
  end
  local dirbuf = fold(treebuf, vim.api.nvim_get_current_win())
  -- :edit from the directory buffer records the jump that <C-o> returns to.
  local ok, err = pcall(vim.cmd.edit, vim.fn.fnameescape(node.link_to or node.absolute_path))
  if vim.api.nvim_get_current_buf() == dirbuf then
    show(dirbuf)
  end
  if not ok then
    error(err, 0)
  end
end

-- <C-o>/<C-i> from the tree: jump from the directory buffer, so the jumplist
-- and the alternate file point at it (anything recorded on the tree buffer
-- dies with it).
local function jump(treebuf, key)
  local keys = vim.v.count1 .. vim.keycode(key)
  if not anchor_of(treebuf) then
    vim.cmd.normal({ keys, bang = true })
    return
  end
  local dirbuf = fold(treebuf, vim.api.nvim_get_current_win())
  vim.cmd.normal({ keys, bang = true })
  if vim.api.nvim_get_current_buf() == dirbuf then
    show(dirbuf)
  end
end

local function map(treebuf)
  local function set(lhs, fn, desc)
    vim.keymap.set('n', lhs, fn, { buffer = treebuf, nowait = true, silent = true, desc = 'nvim-tree: ' .. desc })
  end
  for _, lhs in ipairs({ '<CR>', 'o', '<2-LeftMouse>', '<C-e>' }) do
    set(lhs, function() open(treebuf) end, 'Open in place')
  end
  set('<C-o>', function() jump(treebuf, '<C-o>') end, 'Jump back')
  -- Terminals without CSI u send <C-i> as <Tab>, which nvim-tree maps to
  -- preview; a preview has no window to go to when the tree fills the tab.
  -- Terminals with CSI u send <C-I>, a separate mapping.
  for _, lhs in ipairs({ '<Tab>', '<C-i>' }) do
    set(lhs, function() jump(treebuf, '<Tab>') end, 'Jump forward')
  end
end

---@param dirbuf integer a buffer whose name is a directory, in the current window
show = function(dirbuf)
  local api = require('nvim-tree.api')
  local core = require('nvim-tree.core')
  local view = require('nvim-tree.view')
  -- Entered inside the sidebar: nvim-tree moves the buffer to another window,
  -- and BufEnter fires again there.
  if view.get_winnr() == vim.api.nvim_get_current_win() then
    return
  end

  local dir = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(dirbuf))
  local came_from = vim.fn.expand('#:p')
  vim.bo[dirbuf].buflisted = false
  vim.bo[dirbuf].bufhidden = 'hide'

  -- A fresh visit (not <C-o>/<C-i>) records the directory, so <C-o> comes
  -- back here even when the tree is left with :edit, a picker, etc.
  local jumps, idx = unpack(vim.fn.getjumplist())
  if idx >= #jumps then
    vim.cmd("normal! m'")
  end

  -- nvim-tree keeps one tree per tab.
  if api.tree.is_visible() then
    local treebuf = view.get_bufnr()
    if anchor_of(treebuf) then
      fold(treebuf, view.get_winnr())
    else
      api.tree.close()
    end
  end

  -- Let nvim-tree take over a scratch buffer: no buffer switch, no jump.
  switch_silently(vim.api.nvim_create_buf(false, true))
  vim.cmd.lcd(vim.fn.fnameescape(dir))
  if core.get_cwd() ~= dir then
    core.init(dir)
  end
  view.open_in_win({ hijack_current_buf = true, resize = false })
  core.get_explorer().renderer:draw()

  local treebuf = vim.api.nvim_get_current_buf()
  vim.b[treebuf][ANCHOR] = dirbuf
  vim.api.nvim_create_autocmd('BufWinLeave', {
    buffer = treebuf,
    once = true,
    callback = function() release(treebuf) end,
  })
  map(treebuf)

  -- Put the cursor on the file we came from. A jump onto the directory sets
  -- the cursor after BufEnter, so wait for it.
  if vim.startswith(came_from, dir .. '/') and vim.fn.filereadable(came_from) == 1 then
    vim.schedule(function()
      if vim.api.nvim_get_current_buf() == treebuf then
        api.tree.find_file({ buf = came_from })
      end
    end)
  end
end

-- Call after nvim-tree's setup, with hijack_directories disabled there.
function M.setup()
  vim.api.nvim_create_autocmd('BufEnter', {
    group = vim.api.nvim_create_augroup('tree_in_place', {}),
    nested = true,
    callback = function(args)
      if vim.bo[args.buf].buftype == '' and vim.fn.isdirectory(vim.api.nvim_buf_get_name(args.buf)) == 1 then
        show(args.buf)
      end
    end,
  })
end

return M
