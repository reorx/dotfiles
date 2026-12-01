---
created: 2026-12-01
tags:
  - claude-code
  - herdr
  - zsh
  - settings
---

# 让 shell 里启动的所有 claude 默认精简并以 bypass 运行

## 概要

herdr 新开和恢复 claude 时不经过 `cl`，`cl` 的精简全部不生效，恢复的会话还从 bypass 退回 auto。按 [plan](../plans/2026-11-20-claude-lean-by-default.md) 把 `cl` 关掉的几项重新分配：Artifact、Workflow 改由 `zshrc_fn` export 环境变量（`with-artifact`、新增的 `with-workflows` 在子 shell 里 unset 来单次重开）；bypass、deny ReportFindings、关闭 claude.ai 同步 skill 写进 iCloud 共享 settings；`cl` 只剩 ScheduleWakeup、SessionEnd hook 和 `--dangerously-skip-permissions`；ListAgents 不再禁用，跨会话找人在所有 claude 里都能用。单元测试 68 项全过，cc-probe 和 herdr 实机（包括独立 herdr session 的完整重启恢复）全部按期望通过。实测中发现三处和 plan 推测不一致：恢复时的权限模式规则、fable 恢复后保留了模型，以及每台机器第一次以 bypass 启动时会弹一个默认选 Yes 的“改用 auto 模式”对话框。

## 修改的文件

- `zshrc_fn`（claude 段落）：段首注释改成两层说明；`cl` 前面加 `export CLAUDE_CODE_DISABLE_ARTIFACT=1 CLAUDE_CODE_DISABLE_WORKFLOWS=1`；`cl` 的基础 settings 只剩 SessionEnd hook（`-p` 时是 `{}`），禁用列表只剩 `ScheduleWakeup`（`with-loop` 时不传 `--disallowedTools`），去掉 Artifact 分支，统一 `command claude`；`DEBUG_CL` 改为打印 `[cl] env: CLAUDE_CODE_DISABLE_ARTIFACT=… CLAUDE_CODE_DISABLE_WORKFLOWS=…`（未设置时 `<unset>`）；`with-artifact` 改为 unset 环境变量，新增 `with-workflows`，删除同步 skill 的前缀。`co`、`ag` 两块不是本任务的，没有提交。
- `tests/test_cln.zsh`：source 前先 unset 两个开关和 `CLAUDE_LOOP`；假 claude 把两个变量写进 `$FAKE_CLAUDE_OUT.env`，新增 `claude_env`、`args_in_order`、`args_never_mention`、`settings_lack` 等辅助函数；改写原第 131、136、142–145 行的断言；新增「默认关闭项和单次重开」一节。
- `~/.claude/settings.json`（链接到 iCloud `zack-fair/share/settings.json`，不进仓库）：加 `syncClaudeAiSkills: false`，`permissions.deny` 改为 `["ReportFindings"]`，`permissions.defaultMode` 改为 `"bypassPermissions"`。改前备份为 `~/.claude/settings.json.bak-20261201`。
- `AGENTS.md`：claude 条目改为两层默认、三个前缀、禁止写进 settings 的项目，以及 ListAgents 有意保留。
- `kb/notes/2026-11-03-claude-code-lean-settings-plan.md`：开头说明第 9 节为准；第 1 节末尾补充；8.3、8.4 节按新做法改写；第 9 节重写为 2.1.332 的当前配置。
- `kb/known-issues.md`：新增两条（其他机器的 auto 模式对话框；herdr 恢复丢掉 `cl`、`fable` 的参数）。
- `kb/plans/2026-11-20-claude-lean-by-default.md`：勾选全部步骤，在 Tech Design 里补了几处实测更正。
- 本机 `~/.claude.json`：在测试会话里对 “Make auto mode your default permission mode?” 选了 No，Claude Code 写入 `hasSeenAutoDefaultNudge: true`。这是运行 claude 的副作用，和用户定的 bypass 一致。

## 验收结果

证据在 `tmp/2026-12-01-lean-plan-review/`（不进版本库）：cc-probe 的 `--save` 产物和报告（`ac*.txt`、`*-after.json`、`diff-*.txt`），`skills-before.txt`、`skills-after.txt`。

### 单元测试

`zsh -f tests/test_cln.zsh`：68 项 `ok`，0 项 `FAIL`。先写测试时，26 项新用例失败，原有用例全部通过；改完 `zshrc_fn` 后全过。

### cc-probe（2.1.332，`--interactive --env NO_PROXY=127.0.0.1,localhost`，一律 `--via`）

| 验收标准 | 命令 | 结果 | 实测总数 | plan 预计 |
|---|---|---|---:|---:|
| 1 | `--via claude` + plan 列的 expect | 通过 | 26,633 | — |
| 2 | `--via 'claude --dangerously-skip-permissions'`，和旧的 `claude-bypass.json` 做 diff | 少了 Artifact（13,534）、Workflow（1,906）、ReportFindings（802）、14 个同步 skill（约 3,439）、3 个 artifact skill、workflow-authoring；其余是版本差异 | 26,633（旧 44,415） | 约 25k |
| 4 | `--via cl` + 笔记 9.5 节复查的全部 expect，和旧的 `cl.json` 做 diff | 只多了 ListAgents（752），其余是版本差异 | 24,938（旧 22,834） | 约 23.2k |
| 4 补充 | `--via 'cl --disallowedTools NotebookEdit'` | 通过，调用方的禁用列表照样累加 | 24,930 | |
| 5 | `with-artifact cl` / `with-workflows cl` / `with-artifact claude` / `with-workflows claude` / `with-loop cl` | 全部通过 | 38,536 / 27,080 / 40,231 / 28,775 / 26,633 | |
| 5 补充 | `with-artifact with-workflows cl` | 通过，两项都回来 | 40,676 | |
| 6 | `--via 'claude --permission-mode auto'` | `permission auto` | 26,812 | |

- 实测比预计多约 1.6k，原因是：ListAgents 在 2.1.332 上是 752（plan 按 2.1.321 的 405 估算）；CLAUDE.md 多了约 750–850，AGENTS.md 多了约 250；新的 Yield 工具 290；几个新装的 skill 合计约 500。所有新抓包里 context7、shadcn 两个 MCP 都还在连接中，旧基线里有，这是抓包时机的差异。
- `web-fetch` 内置 agent 在 2.1.332 的所有模式下都没有了（-698），属于版本变化。
- `CLAUDE_CODE_DISABLE_WORKFLOWS` 在 2.1.332 上仍然有效。
- `~/.claude/skills/synced` 里的 14 个同步 skill 在第一次启动时（16:59）都被移进了 `~/.claude/skills/.trash`。

### herdr 实机（默认 session 里新开的 tab，全部 `--no-focus`；另用独立的 `lean-test` session）

| 项 | 做法 | 结果 |
|---|---|---|
| 新 pane 的环境 | `echo $CLAUDE_CODE_DISABLE_ARTIFACT $CLAUDE_CODE_DISABLE_WORKFLOWS` | `1 1`，三个前缀函数都在 |
| 验收标准 1 | `herdr agent start --kind claude`，不带参数，即裸 `claude` | 先弹 auto 模式对话框（见下节），选 No 后为 `bypass permissions on` |
| 验收标准 2 | `herdr agent start --kind claude -- --dangerously-skip-permissions` | 同上；会话里自查：Artifact、Workflow、ReportFindings 都没有，ListAgents、ScheduleWakeup、SendMessage 都有，`anthropic-skills:*` 0 个 |
| 验收标准 3 | 上面的会话退出后，输入 `claude --resume <id>` | `bypass permissions on`，工具和上面相同 |
| 验收标准 4 | `cl` | bypass，没有对话框；自查结果同上，只是 ScheduleWakeup 没有；退出时 SessionEnd hook 照常写了一行 |
| 验收标准 6 | `claude --permission-mode auto` | `auto mode on` |
| 验收标准 8 | `cl` 会话调用 ListAgents（列出 44 个会话，lean-herdr、lean-plain 都在），给 herdr 会话发消息；herdr 会话回复；herdr 会话再用 ListAgents 找到另一个 herdr 会话（裸 `claude`）并发消息，对方回复 | 4 条消息全部直接送达，接收方没有出现批准对话框，herdr 状态从没变成 `blocked` |
| fable 恢复 | 照 herdr skill 的 fable 参数启动（Fable 5.2，effort high），退出后裸 `claude --resume <id>` | 模型仍是 Fable 5.2，effort 变成 xhigh（settings 的 `effortLevel`），bypass |
| 完整重启恢复 | `herdr --session lean-test server` 里开一个 herdr 式 claude 和一个 `cl`，各发一句话，`herdr session stop lean-test` 后再启动 | 两个 pane 都被恢复成 `claude --resume <id>`，都是 bypass；恢复后的 `cl` 会话已精简，但 ScheduleWakeup 回来了；它再次退出时没有写 `CL_SESSION_LOG` |

验完后关掉了测试 tab（`w4Z:t18`），删除了 `lean-test` session，没有碰其他 workspace、tab、pane 和 agent。

## 和 plan 推测不一致的实测

1. **恢复时的权限模式**：plan 推测恢复时取 settings 的 `defaultMode`。实际上 Claude Code 把模式记在会话记录里（`{"type":"permission-mode","permissionMode":…}`），`--resume` 时还原最后记下的模式，只有 bypass 不还原、改取 `defaultMode`。实测：
   - auto 启动的会话，裸 `claude --resume` 后仍是 auto；
   - bypass 会话用 `--settings '{"permissions":{"defaultMode":"auto"}}'` 恢复，变成 auto，复现了以前 herdr 恢复的现象；发一句话后再裸恢复，仍是 auto。

   所以 bypass 启动的会话（现在所有启动方式都是）恢复后一定是 bypass，方案成立。但 PRD「生效时机」说“现在那些被恢复成 auto 模式的会话，等下次 herdr 重启再恢复时会变成 bypass”不对：它们恢复后仍是 auto，要在会话里按 shift+tab 切换，或退出后用 `clr <id>`。实测时在跑的 39 个 claude 会话里有 2 个属于这种情况（plan 写时是 20 个）。
2. **fable 恢复**：plan 推测模型和 effort 都会丢。实际模型保留，只有 effort 丢了。PRD「不做的事」里那句也要相应修正。
3. **cc-probe 看不出 bypass**：2.1.332 的请求里不再有 “While bypass permissions mode is active” 段落，bypass 和 default 都显示 `permission -`。权限模式改由 herdr 里的真实状态栏确认。cc-probe 这边有一个间接信号：`claude-in-chrome` skill 只在非 bypass 模式下出现，直接运行的 `claude` 没有它，和 `--dangerously-skip-permissions` 一致，和 auto、default 不同。
4. **plan 没预见的对话框**：`defaultMode` 是 bypass 时，每台机器第一次启动会弹 “Make auto mode your default permission mode?”，光标默认在 Yes。对照实验：用 `--settings` 把 `defaultMode` 设回 auto，再带 `--dangerously-skip-permissions` 启动，不弹，所以改动前的 `cl` 和 herdr 碰不到它。选 No 只写本机 `~/.claude.json` 的 `hasSeenAutoDefaultNudge: true`，之后不再弹。herdr 把停在对话框上的 agent 报告成 `idle`、`interactive_ready: true`。已登记到 known-issues。
5. 会话之间的消息直接投递、不需要批准：和 plan 根据文档做的推断一致。

## 自行决定、偏离 plan 的地方

- `with-ai-skills` 已删除的检查，改为断言 `with-*` 前缀函数正好是三个，避免测试文件里出现旧名字而让验收标准 9 的 `rg` 命中（plan 的 Tech Design 已注明）。
- 测试比 plan 的表多了几项：直接运行的 `claude` 拿到两个变量；`--disallowedTools ScheduleWakeup` 后面紧跟 flag；`cl -p` 仍传 `--settings`；`with-artifact with-loop fable` 叠加；`DEBUG_CL` 的输出格式。
- 笔记 8.4 节的检查命令除了 plan 要求的 Workflow 那条，也把 `--expect-absent ListAgents` 改成了 `--expect-present`，否则照抄会失败。
- 笔记 9.1 节改成改动前后对比的交互模式数字；这次没有重测 `-p` 模式。
- 在自己开的测试会话里对 auto 模式对话框选了 No，这会写本机 `~/.claude.json`（说明里只允许改共享 settings 这一个仓库外文件）。选 No 和用户定的 bypass 一致，不选就没法继续验收；共享 settings 前后对比没有变化。
- 实机验收时误把 `true` 输入了自己的测试会话 lt-resumed（一条 `pane run` 命令多写了一段），它只回了一句话，没有其他影响。

## 注意事项

- 2.1.332 的二进制把逻辑编译成了字节码，`strings` 只能看到字面量。像对话框的触发条件这类问题，靠对照实验比读字符串更快（这次用 flag 层的 `defaultMode` 做对照）。
- 在 herdr pane 里，claude 退出后马上 `pane run` 下一条命令，会在 claude 还没完全退出时输入，命令会丢。要等 `pane process-info` 显示前台是 `-zsh` 再输入。
- `herdr agent prompt` 对很快答完的提问会报 `agent_prompt_stalled`（5 秒内没看到 working），其实已经答完了，要读屏确认。
- 用独立 herdr session 测重启恢复：`herdr --session <name> server` 起一个无界面的服务，用 `HERDR_SOCKET_PATH=~/.config/herdr/sessions/<name>/herdr.sock` 控制，`herdr session stop <name>` 停，再起一次就会恢复，最后 `herdr session delete <name>`。全程不碰默认 session。

## 遗留问题

- 其他机器第一次启动 claude 时的 auto 模式对话框，要在每台机器上手动选一次 No（已登记 known-issues）。
- herdr 恢复会话丢掉 `cl` 和 `fable` 自带的设置（已登记 known-issues）。
- 2 个现在处于 auto 模式的会话，下次 herdr 重启后仍是 auto，要手动切换。一次性的事，不进 known-issues。
- PRD 里两句和实测不符（「生效时机」里已恢复成 auto 的会话、「不做的事」里 fable 的模型），按规矩没改 PRD，留给用户决定措辞。
- 桌面版、网页版的 code review 因 deny ReportFindings 改为纯文本结果，仍是推测，没有实测。

## 相关文档

- [claude 默认精简 + bypass](../plans/2026-11-20-claude-lean-by-default.md) — 本次按此实现，已勾选步骤并补了实测更正
- [Claude Code 瘦身落地方案](../notes/2026-11-03-claude-code-lean-settings-plan.md) — 更新了 8.3、8.4 和第 9 节
- [cln 会话交接](2026-11-19-cln-transcript-handoff.md) — `cl` 的 SessionEnd hook 和 `cln` 的来历，本次测试沿用
