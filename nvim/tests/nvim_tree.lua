-- Run from the repository root:
-- nvim --headless -c 'luafile nvim/tests/nvim_tree.lua'
--
-- Starts a child nvim with the real config on a directory (like `nvim .`) and
-- drives it with real key input, so the directory takeover, the jumplist, the
-- leader mapping and which-key are all exercised. `-i NONE` keeps jumps from
-- earlier sessions out of the jumplist.
--
-- Two ways of using the tree:
-- - In place (netrw style): a directory buffer shows the tree in its own
--   window; <CR> on a file replaces the tree, <C-o> brings the tree back.
-- - Sidebar: <leader>e opens the tree beside the current file; <CR> opens the
--   file in the other window and the tree stays open.

local root = vim.fn.tempname()
vim.fn.mkdir(root .. '/sub', 'p')
vim.fn.mkdir(root .. '/deep', 'p')
root = vim.uv.fs_realpath(root)
vim.fn.writefile({ 'a' }, root .. '/a.txt')
vim.fn.writefile({ 'b' }, root .. '/sub/b.txt')
vim.fn.writefile({ 'c' }, root .. '/deep/c.txt')

local chan = vim.fn.jobstart({ vim.v.progpath, '--embed', '--headless', '-i', 'NONE', root }, { rpc = true, cwd = root })

local function child(code, ...)
  return vim.rpcrequest(chan, 'nvim_exec_lua', code, { ... })
end

local function input(keys)
  vim.rpcrequest(chan, 'nvim_input', keys)
end

local STATE = [[
  local api = require('nvim-tree.api')
  local node = vim.bo.filetype == 'NvimTree' and api.tree.get_node_under_cursor() or nil
  return {
    ft = vim.bo.filetype,
    tree_visible = api.tree.is_visible(),
    wins = #vim.api.nvim_tabpage_list_wins(0),
    buf = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(0)) or '',
    node = node and node.absolute_path or '',
  }
]]

local function wait_state(desc, pred)
  local state
  local ok = vim.wait(5000, function()
    state = child(STATE)
    return pred(state)
  end, 50)
  assert(ok, desc .. ', got ' .. vim.inspect(state))
  return state
end

-- Put the tree cursor on the node whose absolute path is `path`.
local function tree_cursor_to(path)
  local found = child([[
    local api = require('nvim-tree.api')
    for lnum = 1, vim.fn.line('$') do
      vim.api.nvim_win_set_cursor(0, { lnum, 0 })
      local node = api.tree.get_node_under_cursor()
      if node and node.absolute_path == ... then return true end
    end
    return false
  ]], path)
  assert(found, 'tree must list ' .. path)
end

local function is_tree(s) return s.ft == 'NvimTree' end

-- The tree fills the only window of the tab: no file is on screen.
local function wait_tree_in_place(desc, node)
  local s = wait_state(desc, function(s) return is_tree(s) and (not node or s.node == node) end)
  assert(s.wins == 1, desc .. ': the tree must fill the tab, got ' .. s.wins .. ' windows')
  return s
end

-- The file fills the only window of the tab: the tree is gone.
local function wait_file_alone(desc, file)
  local s = wait_state(desc, function(s) return s.buf == file end)
  assert(not s.tree_visible, desc .. ': the tree must be gone')
  assert(s.wins == 1, desc .. ': the file must fill the tab, got ' .. s.wins .. ' windows')
  return s
end

local function check_in_place()
  local a, b, sub = root .. '/a.txt', root .. '/sub/b.txt', root .. '/sub'

  -- `nvim <dir>` shows the tree in the only window.
  wait_tree_in_place('opening a directory must show the tree')

  -- <CR> on a file replaces the tree; <C-o> brings the tree back, cursor on
  -- the file just left.
  tree_cursor_to(a)
  input('<CR>')
  wait_file_alone('<CR> must replace the tree with the file', a)
  input('<C-o>')
  wait_tree_in_place('<C-o> must bring the tree back', a)

  -- <C-i> goes forward to the file again, and the round trip repeats.
  input('<C-i>')
  wait_file_alone('<C-i> must go forward to the file', a)
  input('<C-o>')
  wait_tree_in_place('a second <C-o> must bring the tree back', a)

  -- Expanded directories survive the round trip.
  tree_cursor_to(sub)
  input('<CR>')
  tree_cursor_to(b)
  input('<CR>')
  wait_file_alone('<CR> on a nested file must replace the tree', b)
  input('<C-o>')
  wait_tree_in_place('<C-o> must bring the tree back with sub/ still expanded', b)

  -- `:edit <dir>` from a file shows the tree in place too; <C-o> from the tree
  -- returns to that file, and <C-i> goes back to the tree.
  input('<C-i>')
  wait_file_alone('<C-i> must go forward to the nested file', b)
  input(':edit ' .. root .. '<CR>')
  wait_tree_in_place(':edit <dir> must show the tree in place', b)
  input('<C-o>')
  wait_file_alone('<C-o> from the tree must return to the file it was opened from', b)
  input('<C-i>')
  wait_tree_in_place('<C-i> must go forward to the tree again')

  -- Leaving a freshly opened tree another way (:edit, a picker) also replaces
  -- it in place instead of pushing the file into a split, and <C-o> comes back.
  tree_cursor_to(a)
  input('<CR>')
  wait_file_alone('<CR> must replace the tree with the file', a)
  input(':edit ' .. root .. '<CR>')
  wait_tree_in_place(':edit <dir> must show the tree in place', a)
  input(':edit ' .. b .. '<CR>')
  wait_file_alone(':edit <file> in the tree must replace it in place', b)
  input('<C-o>')
  wait_tree_in_place('<C-o> after leaving the tree with :edit must bring it back')
end

local function check_sidebar()
  local a, c = root .. '/a.txt', root .. '/deep/c.txt'

  -- <leader>e opens the tree beside the file, focused on the current file even
  -- when it is inside a collapsed directory.
  child('vim.cmd.edit(...)', c)
  wait_file_alone('editing a file must leave it alone in the tab', c)
  input('<Space>e')
  local s = wait_state('<leader>e must focus the tree', is_tree)
  assert(s.node == c, '<leader>e must put the cursor on the current file, got ' .. s.node)
  assert(s.wins == 2, '<leader>e must open the tree beside the file, got ' .. s.wins .. ' windows')

  -- <CR> on another file shows it in the other window; the tree stays open.
  tree_cursor_to(a)
  input('<CR>')
  s = wait_state('<CR> in the sidebar must open the file', function(s) return s.buf == a end)
  assert(s.tree_visible, '<CR> in the sidebar must keep the tree open')
  assert(s.wins == 2, '<CR> in the sidebar must reuse the file window, got ' .. s.wins .. ' windows')

  -- <leader>e from the file focuses the tree on it; <leader>e in the tree closes it.
  input('<Space>e')
  s = wait_state('<leader>e must focus the open tree', is_tree)
  assert(s.node == a, '<leader>e must move the cursor to the current file, got ' .. s.node)
  input('<Space>e')
  wait_file_alone('<leader>e in the tree must close it', a)

  -- Going back to the directory while the sidebar is open: the sidebar closes
  -- and the tree fills the file window.
  input('<Space>e')
  wait_state('<leader>e must reopen the tree', is_tree)
  input('<C-w>p')
  wait_state('<C-w>p must return to the file', function(s) return s.buf == a end)
  input(':edit ' .. root .. '<CR>')
  wait_tree_in_place(':edit <dir> with the sidebar open must show the tree in place')
end

local function check_mapping()
  -- <leader>e must not share a prefix with any other normal-mode mapping,
  -- otherwise nvim waits for 'timeoutlen' before toggling the tree.
  local clashes = child([[
    local out = {}
    for _, m in ipairs(vim.api.nvim_get_keymap('n')) do
      if m.lhs ~= ' e' and vim.startswith(m.lhs, ' e') then out[#out + 1] = m.lhs end
    end
    for _, m in ipairs(vim.api.nvim_buf_get_keymap(0, 'n')) do
      if vim.startswith(m.lhs, ' e') then out[#out + 1] = m.lhs end
    end
    return out
  ]])
  assert(#clashes == 0, '<leader>e clashes with ' .. vim.inspect(clashes))
end

local function check_nvim_tree()
  check_in_place()
  check_sidebar()
  check_mapping()
  print('PASS: directories show the tree in place and <C-o> returns to it; <leader>e opens a sidebar that stays open')
end

local passed, failure = pcall(check_nvim_tree)
pcall(vim.rpcrequest, chan, 'nvim_command', 'qa!')
vim.fn.jobstop(chan)
vim.fn.delete(root, 'rf')
if not passed then
  print(failure)
  vim.cmd('cquit 1')
end
vim.cmd('qa!')
