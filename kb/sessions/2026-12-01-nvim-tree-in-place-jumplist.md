---
created: 2026-12-01
tags:
  - neovim
  - nvim-tree
  - jumplist
  - keymap
  - testing
---

# nvim-tree 改为 netrw 式就地目录树：`<C-o>` 能回到目录树，侧边栏打开文件后保持打开

## 概要

上次（2026-11-16）为了让目录树在打开文件后隐藏，开启了 `quit_on_open`。之后用户发现：`nvim <dir>` 进入目录树，回车打开文件，再按 `<C-o>`，看到的是空白页，回不到目录树。排查后的根因是：nvim-tree 自带的 `hijack_directories` 会把目录 buffer 改名成 `NvimTree_1` 并设成 `bufhidden=wipe`，jumplist 里因此没有目录可回。铺满窗口的目录树里按回车时，nvim-tree 先 `vsplit` 出新窗口打开文件，再关掉目录树窗口，新窗口的 jumplist 里同样没有目录树。于是 `<C-o>` 跳到的是 shada 里上次会话留下的条目。probe 中跳到了另一个项目的旧目录 buffer，nvim-tree 不接管这种 buffer，所以显示为空白。

用户重新明确了两条预期：(1) 打开目录、回车打开文件后目录树消失，`<C-o>` 回到只有目录树的界面；(2) 有文件时 `<leader>e` 打开目录树，聚焦并定位到当前文件，在里面回车后右侧换成所选文件，目录树保持打开。

实现方式仿照 netrw，新建 `nvim/lua/tree_in_place.lua`：关闭 nvim-tree 的 `hijack_directories`，改由自己的 BufEnter 接管目录 buffer。目录 buffer 保留原名，设为隐藏、不列出，留在 jumplist 里作锚点。目录树是另起的 buffer，叠在它上面：先 `keepjumps` 切到一个 scratch buffer，再让 nvim-tree 就地接管它，整个过程不产生跳转。在就地树里按回车时，先不记跳转地退回目录 buffer，再 `:edit` 文件，这样跳转记在目录上，`<C-o>` 能回来。侧边栏不再 `quit_on_open`。`<leader>e` 改为：在目录树里按就关闭，在文件里按就打开或聚焦目录树并定位当前文件。

## 修改的文件

- `nvim/lua/tree_in_place.lua`（新增）：就地目录树。BufEnter 遇到目录 buffer 时铺开目录树。在就地树里覆盖以下按键：`<CR>`/`o`/`<2-LeftMouse>`/`<C-e>` 就地打开文件；`<C-o>` 和 `<Tab>`/`<C-i>` 先退回目录 buffer 再跳转。树 buffer 的 BufWinLeave 会让 nvim-tree 放弃对这个窗口的记录，避免它的 eject 逻辑把下一个 buffer 挤进 split。从 jumplist 以外的途径进入目录时（启动、`:edit <dir>`、`<C-^>`），会先 `m'` 把目录记进 jumplist。返回目录树后，光标定位到来时的文件。同一个 tab 里已有目录树时，侧边栏会被关掉，别的窗口里的就地树则退回成目录 buffer（nvim-tree 每个 tab 只有一棵树）。
- `nvim/lua/plugins/common.lua`：去掉 `quit_on_open`，`hijack_directories.enable = false`，setup 之后调用 `require('tree_in_place').setup()`。`<leader>e` 从 `NvimTreeFindFileToggle` 改为函数：在 NvimTree 里执行 `NvimTreeClose`，否则执行 `NvimTreeFindFile`。
- `nvim/tests/nvim_tree.lua`：按两条预期重写。子 nvim 加 `-i NONE`，排除 shada 里的旧跳转。就地部分覆盖：回车替换目录树；`<C-o>` 回到目录树，光标落在原文件上；`<C-i>` 前进；多次往返；子目录展开状态保持；从文件 `:edit <dir>` 后 `<C-o>`/`<C-i>` 来回；在目录树里用 `:edit` 离开后，文件就地替换目录树、不被挤进 split，`<C-o>` 能回来。侧边栏部分覆盖：定位到折叠目录中的文件；回车后侧边栏保持打开；`<leader>e` 在文件里聚焦、在目录树里关闭；侧边栏开着时 `:edit <dir>` 会改为就地显示。最后检查 `<leader>e` 没有前缀冲突。
- `AGENTS.md`：更新 nvim-tree 回归检查的触发条件和覆盖范围。

## 注意事项

- TDD 顺序：新测试在旧配置上失败于「`<C-o>` must bring the tree back」。另做了两个变异检查：去掉 `m'` 后，测试失败于「`<C-o>` after leaving the tree with `:edit`」；去掉 BufWinLeave 的 release 后，测试失败于「`:edit <file>` in the tree must replace it in place」。
- 只要发生「切换到别的 buffer」，就会在 jumplist 里留下一条记录。这包括 nvim-tree 内部的 `:buffer N`，`keepjumps` 也不会传进嵌套命令。所以不能用公开的 `api.tree.open({ current_window = true })`，只能调用 nvim-tree 内部的 `core.init`、`view.open_in_win({ hijack_current_buf = true, resize = false })`、`view.abandon_current_window()`，和 `lib.open` 的做法一致。nvim-tree 升级后要先跑测试。另外不能用 `hijack_unnamed_buffer_when_opening`，因为它走的 `resize = true` 会执行 `wincmd H` 并把窗口宽度改成 30，多窗口时会打乱布局。
- 用 Ctrl-O/Ctrl-I 跳转时，光标位置是在 BufEnter 之后才设置的，所以返回目录树时的光标定位要用 `vim.schedule`。
- 在 nvim 里，`<C-i>` 默认等同于 `<Tab>`，而 nvim-tree 把 `<Tab>` 映射为 preview。`<Tab>` 和 `<C-I>` 是两条独立的映射，所以两个键都要显式映射。
- jumplist 里记录的是 buffer 号，buffer 被 wipe 后，指向它的记录也会被清掉。因此，凡是记在树 buffer 上的跳转，都会随这个 buffer 一起消失。
- 实机验收：在 tmux 里运行真实 TUI 的 nvim，依次执行打开目录 → 回车 → `<C-o>` → `<C-i>` → `<leader>e` → 侧边栏回车，画面都符合预期。边界情况用 probe 跑过，都没有报错，状态也合理：启动后立即按 `<C-o>`、就地树里按 `q`/`<leader>e`、侧边栏里 `:edit <dir>` 或 `<C-o>` 到目录、两个窗口争用目录树、`<C-e>` 就地打开、侧边栏 `<Tab>` 仍是 preview。脚本和输出在本地忽略目录 `tmp/2026-12-01-nvim-tree-jumplist/`。

## 遗留问题

- 通过 `<C-o>`/`<C-i>` 回到目录树后，如果不是用回车，而是用 `:edit`、picker 等方式离开，那么离开时的跳转记在树 buffer 上，随它被 wipe 后就没了，再按 `<C-o>` 会跳过目录树。用回车离开，或第一次进入目录时离开，都不受影响。要彻底解决，得让树 buffer 本身常驻，这需要改 nvim-tree 内部的 buffer 管理，所以暂不处理。
- 在侧边栏窗口里执行 `:edit <dir>` 或 `<C-o>` 到目录时，nvim-tree 的 eject 逻辑会先接手，结果是侧边栏和文件都保持不变，没有切换成就地显示。状态是合理的，只是和直觉不完全一致。
- 同一个 tab 里有两个窗口都显示目录时，目录树只出现在当前窗口，另一个窗口显示的是空白的目录 buffer，进入那个窗口后目录树才会移过去。
- tmux 发送的 `C-i` 实际上是 Tab，所以支持 CSI u 的终端发出的独立 `<C-I>` 没有在真实终端里验证过，不过它已经单独映射。

## 相关文档

- [nvim-tree 打开文件后自动隐藏](2026-11-16-nvim-tree-quit-on-open.md) — 上一轮实现（`quit_on_open`），本次推翻并替换
