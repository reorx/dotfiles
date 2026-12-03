# Known Issues

> 当前 dotfiles 里已知、待后续处理的问题：缺陷、简化实现、未验收项、待建流程。只反映最新状态，解决了就删掉条目，经过记到 `kb/sessions/`。

## claude：其他机器第一次以 bypass 启动时弹出“改用 auto 模式”对话框，默认选中 Yes

- 记录：2026-12-01（实现 [claude 默认精简 + bypass](plans/2026-11-20-claude-lean-by-default.md) 时实测，Claude Code 2.1.332）
- 共享 settings 的 `defaultMode` 改成 `bypassPermissions` 以后，每台机器第一次启动 claude（直接运行、`cl`、herdr 新开或恢复都算）会弹 “Make auto mode your default permission mode?”，光标默认在 “Yes, set auto mode as my default permission mode”。`defaultMode` 是 auto 时不弹（对照实测）。
- 风险：herdr 把停在这个对话框的 agent 报告成 `idle`，`herdr agent prompt` 不会拦，它发出的 Enter 会选中 Yes。2.1.332 源码里，选 Yes 会把 `permissions.defaultMode: "auto"` 写进 user settings，也就是共享 settings，所有机器一起退回 auto。无人值守的 herdr 会话也会一直停在对话框上。
- 弹出条件（2.1.332 源码）：本机 `~/.claude.json` 没有 `hasSeenAutoDefaultNudge`，user settings 的 `defaultMode` 不是 auto，并且 project、local、`--settings`、managed 这几层都没有设置 `defaultMode`。所以共享 settings 里没有能关掉它的开关，只能每台机器各处理一次。
- 已处理的机器：mac mini（hostname `Genji`）。选 “No, keep bypass permissions” 只在那台机器的 `~/.claude.json` 写 `hasSeenAutoDefaultNudge: true`，共享 settings 不变，之后启动不再弹。
- 处理方向：共享 settings 经 iCloud 同步后其他机器立刻受影响，和是否拉取 dotfiles 无关。在每台其他机器上先手动启动一次 claude 选 No（或在那台机器的 `~/.claude.json` 里加 `"hasSeenAutoDefaultNudge": true`），再让 herdr 派发任务。全部机器处理完就删掉这一条。

## claude：status line 在 `/compact` 之后把空闲会话显示成 `running`

- 记录：2026-12-03（整理 [status line 现状](../status%20line.md) 时用实际 transcript 复现）
- `/compact` 写进 transcript 的命令记录和 `<local-command-stdout>` 是没有 `isMeta` 的 `user` 条目，`statusline-command.sh` 的轮次计时把它们当成新提问。会话空闲时一直显示 `running` 加增长的时间，容易误判成还在干活。
- 处理方向：计时解析里跳过本地命令的条目，先在 `test_statusline_line.py` 里加复现用例。实测 `/compact` 的记录以 `<command-name>` 开头、输出以 `<local-command-stdout>` 开头；会真正发起一轮的 skill 命令（`/herdr`）以 `<command-message>` 开头，不能一起跳过。

## claude：herdr 恢复会话一律运行裸的 `claude --resume <id>`，`cl` 和 `fable` 自带的设置会丢

- 记录：2026-12-01（[claude 默认精简 + bypass](plans/2026-11-20-claude-lean-by-default.md)，用独立 herdr session 实测重启恢复）
- herdr 只记会话 ID，不记启动参数。环境变量和共享 settings 里的精简项、bypass 都还在，但下面几项会丢：
  - `cl` 对 ScheduleWakeup 的关闭（多约 1.7k tokens）；
  - `cl` 的 SessionEnd hook：恢复后的 `cl` 会话退出时不会记进 `CL_SESSION_LOG`，`cln` 不传 ID 时可能接上更早的会话（stderr 会显示接的是哪个）；
  - `fable` 的 effort：从 high 退回 settings 的 `effortLevel`（xhigh）。模型会保留（恢复后仍是 Fable 5.2）；
  - `fable` 函数设置的 `CLAUDE_CODE_DISABLE_ADVISOR_TOOL=1`。
- 处理方向：herdr 没有给 agent 加启动参数的选项，向 herdr 上报自定义恢复命令要和 `herdr:claude` 抢 pane，plan 里都已否决。需要找 herdr 的新能力，或者接受现状。

## nvim：`<leader>W`（vim-suda）还没在真实 sudo 下写过 root 文件

- 记录：2026-09-28（`:w !sudo tee %` 改用 vim-suda 时发现）
- 现有验证用的是 PATH 上的假 `sudo`：它模拟「没有缓存凭据、只接受固定密码」，并通过 `--listen` 给 headless nvim 发真实按键。验证覆盖了 suda 的完整流程：`sudo -n` 失败 → `inputsecret()` 询问密码 → `sudo -S -- dd`。结果是密码正确时写入成功，错误时文件不变。真实 sudo 需要输入用户密码，所以没做端到端测试。
- 验收方法：`sudo sh -c 'echo old > /tmp/suda-check'`，用 nvim 打开这个文件并修改，按 `<leader>W`，输入密码后执行 `cat /tmp/suda-check`，应显示新内容。

## nvim：`nvim/lsp/*.lua` 与 nvim-lspconfig 同名的键冲突时，以 lspconfig 为准

- 记录：2026-09-28（把 pyright 配置移到 `nvim/lsp/pyright.lua` 时实测）
- rtp 上的合并顺序是：先 `nvim/lsp/<name>.lua`，后 nvim-lspconfig 自带的 `lsp/<name>.lua`，同名键后者覆盖前者。目前我们设置的键 lspconfig 都没有用到：pyright 的 `settings.python.analysis.autoImportCompletions`，以及 gopls 的 `on_attach`（保存时整理 import 并格式化）。所以现在都生效。
- 风险：以后 lspconfig 如果也设置了这些键，我们的值会被悄悄覆盖，不会有任何报错。表现是 pyright 又开始从整个库补全 import，或者 Go 文件保存时不再格式化。
- 处理方向：出现上述症状时，把对应文件挪到 `nvim/after/lsp/<name>.lua`。放在 `nvim/lsp/` 是用户指定的位置，这是有意的选择。

## nvim：历史配置的回归测试仍未纳入版本管理

- 记录：2026-09-28
- 这一轮验证 nvim 配置用的 headless 测试脚本都放在 gitignore 的 `tmp/` 下，换机器或清理 `tmp/` 后就没了，下次改配置时也不会自动运行：
  - `tmp/nvim-ts/run.sh`（treesitter 解析与高亮）；
  - `tmp/nvim-task3/run.sh`（诊断显示、诊断跳转、折叠、pyright 配置、LSP 映射）；
  - `tmp/nvim-round2/`（foldlevel、vim-suda、gopls 保存钩子）；
  - `tmp/2026-09-28-winborder/capture.sh`（在 herdr pane 里抓取真实 TUI 的浮窗画面）。
- 处理方向：挑出稳定的用例，放进 `nvim/tests/`，配一个统一的入口脚本。要注意测试会加载真实配置和共享的插件目录：删除插件后如果用旧配置去跑，lazy 会把插件重新装回来。
