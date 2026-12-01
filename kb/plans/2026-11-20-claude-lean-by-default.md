---
created: 2026-11-20
tags:
  - claude-code
  - herdr
  - zsh
  - settings
---

# 让 herdr 启动和恢复的 claude 默认精简，并保持 bypass 权限

## PRD

### 背景

`cl` 是我在 shell 里启动 Claude Code 的统一入口。2026-11-03 和 11-10 两轮精简后，它去掉了一批用不上的工具和 skill，每个会话首个请求从约 44.6k tokens 降到约 22.8k（见[瘦身笔记](../notes/2026-11-03-claude-code-lean-settings-plan.md)）。

但 herdr 启动 claude 时不经过 `cl`：

1. **herdr 新开 agent**：直接运行 `claude --dangerously-skip-permissions`。`cl` 的精简全部不生效，首个请求约 44.4k，比 `cl` 多约 21.6k。其中 Artifact 约 14.5k，claude.ai 同步 skill 约 3.4k，Workflow 约 2.0k，ScheduleWakeup 约 1.6k，ReportFindings 和 ListAgents 合计约 1.2k。
2. **herdr 重启后恢复 agent**：对每个会话运行 `claude --resume <会话>`，不带其他参数，不管它原来是用 `claude`、`cl` 还是 `fable` 启动的。恢复出来的会话不但没精简，权限模式还从 bypass 退回到默认的 auto 模式（Claude Code 恢复会话时不保留权限模式）。恢复前直接执行的命令，恢复后会被自动模式拦下或要求确认，无人值守的任务因此卡住，同一个会话前后表现不一致。写这份 plan 的会话本身就是一例：它被 herdr 恢复后，状态栏显示 "auto mode on"，Artifact 工具也回来了。当时本机有 20 个这样被恢复的会话。

herdr 启动 claude 时用的命令名是写死的，配置里也没有附加启动参数的选项，所以没法让 herdr 改走 `cl`。之前考虑过接管 `claude` 这个命令名、另写一个 herdr 专用的启动脚本，都因为太绕被否决。剩下的办法是改 claude 自己的默认行为：有环境变量的项用环境变量关，没有的写进所有机器共享的 Claude Code 用户设置。

另一方面，`cl` 去掉的 ListAgents 其实在用。它是跨会话消息的“找人”工具：herdr 里并行干活的多个会话靠它找到协调者或彼此，再互发消息，例如 worker 完成后向协调者汇报，两个 worker 发现共用同一个测试库时互相提醒。herdr 启动的会话不经过 `cl`，所以这套协作现在还能用；`cl` 启动的主会话则找不到别的会话。

### 目标

从 shell 启动的每个 claude，包括直接运行的、herdr 新开的、herdr 恢复的，默认都去掉 Artifact、Workflow、ReportFindings 和 claude.ai 同步 skill，并以 bypass 权限模式运行。`cl` 在此基础上再去掉 ScheduleWakeup。跨会话消息在所有 claude 里都完整可用，`cl` 启动的会话也能找到其他会话。

### 功能与交互

#### 各种启动方式的结果

| 启动方式 | Artifact | Workflow | ReportFindings | claude.ai 同步 skill | ScheduleWakeup | ListAgents（跨会话找人） | 权限模式 |
|---|---|---|---|---|---|---|---|
| shell 里直接运行 `claude` | 关 | 关 | 关 | 关 | 开 | 开 | bypass |
| herdr 新开 claude agent | 关 | 关 | 关 | 关 | 开 | 开 | bypass |
| herdr 重启后恢复的会话（不管原来怎么启动） | 关 | 关 | 关 | 关 | 开 | 开 | bypass |
| `cl` 及基于它的命令（`clc`、`clr`、`clfast`、`cln`、`fable`、`sonnet` 等） | 关 | 关 | 关 | 关 | 关 | 开 | bypass |
| IDE 插件、桌面 app 里的 claude | 开 | 开 | 关 | 关 | 开 | 开 | bypass |

- 首个请求的预计大小，以验收实测为准：
  - herdr 启动和恢复的会话：从约 44.4k 降到约 25k，比 `cl` 只多 ScheduleWakeup（约 1.6k）；
  - `cl`：从约 22.8k 升到约 23.2k，多出的是 ListAgents（约 0.4k）。
- 直接运行 `claude` 也变成精简加 bypass，这是这次有意改变的行为。以前直接运行 `claude` 是拿到"完整版"的办法，以后要用前缀单次重开（见下文）。
- IDE 插件和桌面 app 通常读不到 shell 里的设置，所以 Artifact 和 Workflow 照旧在。bypass、ReportFindings 的关闭和同步 skill 的关闭来自共享用户设置，对它们同样生效。这一点已经确认接受。

#### 单次重开

前缀写在命令前面，只影响这一次启动，可以叠加（如 `with-artifact with-workflows cl`）：

| 前缀 | 重开什么 | 对 `cl` | 对直接运行的 `claude` |
|---|---|---|---|
| `with-artifact` | Artifact 工具和它附带的 skill | 有效（不变） | 有效（新增） |
| `with-workflows` | Workflow 工具（本地 `/code-review`、ultracode 要用） | 有效（新增） | 有效（新增） |
| `with-loop` | ScheduleWakeup（不带间隔的 `/loop`） | 有效（不变） | 不需要，本来就开着 |

- `with-ai-skills` 删除。同步 skill 改为所有地方默认关闭后，没有办法单次重开。想要回来只能改共享用户设置，所有机器同时生效，而且要重新下载。这个前缀过去只用过一次，同步 skill 本身也只被调用过一次，这个代价已经确认接受。
- 过去重开 Workflow 的写法 `cl --settings '{"enableWorkflows": true}'` 以后不再生效，改用 `with-workflows cl`。
- ReportFindings 和现在一样，没有单次重开的办法。
- 某次启动想回到非 bypass 的权限模式，用 Claude Code 自带的启动参数指定（如 `claude --permission-mode auto`），只对这一次生效。

#### 生效时机

- **Artifact、Workflow 的开关**：只对改动之后新开的 shell 生效，包括新开的 herdr pane、新的终端窗口，以及 herdr 重启后恢复时新建的 pane。改动之前就开着的 pane 里再运行 `claude`，仍是旧行为，要开新 pane 或重新加载 shell 配置。
- **bypass、ReportFindings 和同步 skill 的关闭**：写进共享用户设置后，之后新启动或恢复的会话立即生效，不用重开 shell。已经同步到本机的 skill 会在下一次启动 claude 时被移进回收区，过一段时间自动删除。
- **ListAgents 回到 `cl`**：改动后新启动的 `cl` 会话就有。
- **已经在运行的会话**不受影响。现在已经处于 auto 模式的会话，以后再被恢复仍是 auto（恢复时沿用会话里记下的模式，只有原来是 bypass 时才取默认设置）。要在会话里按 shift+tab 切到 bypass，或者退出后用 `clr <会话>` 重开。

#### 其他机器

- 共享用户设置通过 iCloud 同步，bypass、关闭 ReportFindings、关闭同步 skill 会同时在所有机器生效。
- Artifact、Workflow 的开关和 `cl` 的变化跟着 dotfiles 走，其他机器拉取 dotfiles 并开新 shell 后才生效。在此之前，那些机器上的 claude 已经是 bypass、没有同步 skill，但仍带 Artifact 和 Workflow。

### 不做的事

- herdr 启动和恢复的会话不去掉 ScheduleWakeup（约 1.6k）。它没有环境变量可关，写进共享设置又会让 `with-loop` 失效；而且模型在 herdr 启动的会话里会自己用它来等待长任务。
- 不关闭跨会话消息，也不改接收消息的规则（默认按双方权限模式决定是否要批准）。
- 不保留同步 skill 的单次重开。
- herdr 恢复会话时丢掉 `cl` 和 `fable` 自带参数的问题，这次只解决 bypass 和上述几项。其余几项照旧会丢：ScheduleWakeup 的关闭，`cl` 用来给 `cln` 记录会话的退出记录，`fable` 的 effort（模型会保留）。
- 不接管 `claude` 这个命令名，不写 herdr 专用的启动脚本，不自己向 herdr 上报恢复命令。
- 不让 IDE 插件、桌面 app 里的 claude 去掉 Artifact 和 Workflow。
- 不改 herdr skill 里写的启动参数。它带的 `--dangerously-skip-permissions` 以后是多余的，但不影响结果。

### 验收标准

1. 在改动后新开的 shell 里直接运行 `claude`：没有 Artifact、Workflow、ReportFindings、claude.ai 同步 skill，有 ListAgents，权限模式为 bypass。
2. herdr 新开一个 claude agent：同第 1 条。
3. 用 herdr 恢复会话时的同一条命令（`claude --resume <会话>`）恢复一个已有会话：权限模式为 bypass，没有 Artifact、Workflow、ReportFindings 和同步 skill。
4. `cl`：没有 Artifact、Workflow、ReportFindings、同步 skill 和 ScheduleWakeup，有 ListAgents，权限模式为 bypass；首个请求约 23.2k。
5. 前缀：`with-artifact cl` 和 `with-artifact claude` 带 Artifact；`with-workflows cl` 和 `with-workflows claude` 带 Workflow；`with-loop cl` 带 ScheduleWakeup。每个前缀只重开自己那一项，叠加使用时各项都重开。`with-ai-skills` 不再存在。
6. `claude --permission-mode auto` 启动的会话处于 auto 模式。
7. `cln` 及其他基于 `cl` 的命令照常工作。
8. 两个 herdr 启动的会话之间能互相找到并发消息，`cl` 启动的会话也能找到它们。
9. 仓库说明和瘦身笔记里描述当前配置的部分写的是新的行为和用法，不再出现 `with-ai-skills`、`cl --settings '{"enableWorkflows": true}'` 这类已失效的写法。

## Tech Design

### 现状

**`zshrc_fn` 的 claude 段落**（第 201–255 行，经 `~/.zshrc_fn` 链接；`zshrc:408` 在交互式 zsh 里 source 它，bash 不读）：

- `cl` 用 jq 拼出 `--settings` 的基础 JSON：`{enableWorkflows: false}`，加上 SessionEnd hook（`-p`/`--print` 时不加），再加上 `{syncClaudeAiSkills: false}`（设置了 `CLAUDE_AI_SKILLS` 时不加）。调用方自带的内联 `--settings` 用 `jq '$base * .'` 深度合并进去。
- `disallowed=(ReportFindings ListAgents)`，没有 `CLAUDE_LOOP` 时再加 ScheduleWakeup，以 `--disallowedTools <逗号列表> --dangerously-skip-permissions` 传入。`--disallowedTools` 是可变参数，会吞掉后面不带 `-` 的参数，所以后面紧跟一个 flag。
- Artifact：设置了 `CLAUDE_ARTIFACT` 时运行 `env -u CLAUDE_CODE_DISABLE_ARTIFACT claude …`，否则运行 `CLAUDE_CODE_DISABLE_ARTIFACT=1 command claude …`。
- 三个前缀函数 `with-artifact`、`with-ai-skills`、`with-loop` 都是在子 shell 里 export 一个标记变量（`CLAUDE_ARTIFACT`、`CLAUDE_AI_SKILLS`、`CLAUDE_LOOP`），再运行后面的命令，由 `cl` 读标记。
- 基于 `cl` 的命令：`ccglm`、`clapi`、`clfast`、`clc`、`clr`、`cln`、`sonnet`、`fable`（另设 `CLAUDE_CODE_DISABLE_ADVISOR_TOOL=1`）。

**`~/.claude/settings.json`**：链接到 iCloud 的 `zack-fair/share/settings.json`，所有机器共用。目前 `permissions.defaultMode` 是 `"auto"`，`permissions.deny` 是 `[]`，`skipDangerousModePermissionPrompt: true`（进入 bypass 不弹确认），没有 `syncClaudeAiSkills`。`env` 块里有 `HTTPS_PROXY`、`CLAUDE_CODE_DISABLE_TERMINAL_TITLE` 等，没有任何 `CLAUDE_CODE_DISABLE_*` 开关项。已有备份 `settings.json.bak-20261103`、`.bak-20261110`。

**herdr 0.9.5 怎么启动和恢复 claude**：

- `herdr agent start --kind claude` 把 `claude <参数>` 当作一行命令输入 pane 里的交互式登录 zsh（pane 进程的父进程是 `-zsh`，zsh history 里有 86 条 `claude --resume <id>`）。参数来自 herdr skill（`~/.claude/skills/herdr/SKILL.md` 第 131、190 行）：claude 一律加 `--dangerously-skip-permissions`，fable 再加 `--model fable --effort high`。
- 恢复时同样在新 pane 的 shell 里输入 `claude --resume <id>`。`herdr agent list --json` 里每个会话只记了 `agent_session: {kind: "id", source: "herdr:claude", value: <id>}`，没有原来的启动参数，所以 `cl`、`fable` 启动的会话也被恢复成裸的 `claude --resume <id>`。
- Claude Code 恢复会话时，权限模式取自 settings 的 `defaultMode`，不沿用原来的模式。依据：被恢复的会话都显示 "auto mode on"，正好是现在的 `defaultMode`。
  - **2026-12-01 实测更正**（2.1.332，第 5 步）：模式记在会话记录里（`{"type":"permission-mode", …}`），`--resume` 时还原最后记下的模式，只有 bypass 不还原、改取 `defaultMode`。所以 bypass 启动的会话恢复后是 bypass，这次的方案成立；但最后处于 auto 的会话（包括之前被 herdr 恢复成 auto 的）恢复后仍是 auto。实测时在跑的 39 个 claude 会话里有 2 个属于后者。
- herdr 的配置里没有给 agent 加启动参数的选项。`pane report-agent-session -- <resume_argv>` 可以自定义恢复命令，但上报方要先占住 pane，而 pane 已经被 herdr 自己的 `herdr:claude` 占住。

**相关实测**（Claude Code 2.1.321，证据在 `tmp/2026-11-13-claude-vs-cl/`，不进版本库）：

| 编号 | 做法 | 结果 |
|---|---|---|
| T1 | `CLAUDE_CODE_DISABLE_WORKFLOWS=1` | Workflow 工具和 workflow-authoring skill 都消失 |
| T2 | 同时设置 `CLAUDE_CODE_DISABLE_WORKFLOWS=1` 和 `--settings '{"enableWorkflows": true}'` | Workflow 仍然没有，只能去掉环境变量来重开 |
| T3 | `CLAUDE_CODE_MANAGED_SETTINGS_PATH` 指向自建的 managed settings | 无效（正式版里这个函数是空的） |
| T4 | `--settings '{"permissions": {"defaultMode": "bypassPermissions"}}'` | 权限模式为 bypass |
| T5（2.1.327） | `--settings '{"permissions": {"deny": ["ReportFindings", "ListAgents"]}}'` | 两个工具都从工具列表里消失，Bash 仍在 |

源码里查过、确认没有环境变量的：`syncClaudeAiSkills`、ScheduleWakeup、ReportFindings、ListAgents、权限模式。（`CLAUDE_CODE_EVEN_MORE_DANGEROUSLY_SKIP_PERMISSIONS` 只管 bypass 模式下危险的 rm 是否询问，不能用来切换权限模式。）

**同步 skill 的开关**（读 2.1.332 的二进制，证据在 `tmp/2026-12-01-lean-plan-review/`）：

- 只要任意一层设置为 `false` 就关，`true` 不起作用。
- schema 说明：写在 user settings 里时，不再下载新的 skill，已同步的 skill（`~/.claude/skills/synced`）对之后启动的会话隐藏、不能再运行，并在下次启动时移到 `~/.claude/skills/.trash`，`cleanupPeriodDays` 到期后删除；重新开启时是重新下载，不是恢复。写在 `--settings` 或 `.claude/settings.local.json` 里只隐藏，不移动文件。
- 同步生效的前提之一是 user settings 这一层被启用（`isTierInPlay` 检查 `userSettings`）。所以想绕开 user settings 单次重开（`--setting-sources project,local`）的话，同步也会一起关掉，没有可用的单次重开办法。

**跨会话消息**（[官方文档](https://code.claude.com/docs/en/cross-session-messaging)，2.1.224 起默认开启）：

- ListAgents 列出能用 SendMessage 联系的会话：本机会话、云端会话、Remote Control 会话，以及当前会话自己的子 agent。会话名由 Claude Code 自动分配（形如 `cw-edge-64`），也可以用 `--name`、`/rename` 设置。
- 发送和接收分开控制：deny ListAgents 不影响接收（接收由 `crossSessionInbound` 控制），也不影响按名字或 `@` 提及发消息，只是没法列出有哪些会话。
- 不设置 `crossSessionInbound` 时，按双方的权限模式决定：接收方是 bypass 时，只直接投递同样是 bypass 的发送方的消息；接收方是 auto 等需要确认的模式时，来自 bypass 发送方的消息要等批准，默认 5 分钟不批就丢掉。
- 本机实际使用：会话记录里有 18 个会话调用过 ListAgents，其中 5 个在 11-10（`cl` 关掉它）之后，都是 bypass 模式、不经过 `cl` 启动的会话。这些会话里共有 12 次 SendMessage，全部按名字发送，用于 worker 向协调者汇报、worker 之间互相提醒（如 “Warn about shared test DB collision”）。一次列出的会话有 36 到 43 个。

**测试** `tests/test_cln.zsh`：在 `zsh -f` 下 source `zshrc_fn`，用一个假 claude 把收到的参数以 NUL 分隔写进 `$FAKE_CLAUDE_OUT`，检查 `--settings` 的 JSON 和参数列表。和本次改动相关的断言：

- 第 131 行：带调用方 settings 时 `syncClaudeAiSkills` 为 false；
- 第 136 行：`cl -p` 的 settings 里 `enableWorkflows` 为 false；
- 第 142–145 行：`with-ai-skills cl` 不带 `syncClaudeAiSkills`、仍带 hook。

**文档**：

- `AGENTS.md` 的 claude 条目。
- 瘦身笔记：
  - 第 1、3 节是 11-03 的方案（同步 skill 走 `--settings`、`with-ai-skills`），第 6、7 节是当时的验证记录；
  - 8.3 节（各工具的关法，ListAgents 一行写的是“只用于给其他 session 发消息”）、8.4 节（第 345 行用 `--settings` 重开 Workflow 的检查命令）；
  - 第 9 节（最终配置）：9.2 节写着 settings 里“不能有 `syncClaudeAiSkills` 和 `permissions.deny` 工具规则”，9.3 节写的同步 skill 体积约 0.9k，实测约 3.4k。

### 方案

把 `cl` 关掉的几项按"能不能用环境变量关、需不需要单次重开"重新分配，各放到 shell 里启动的每个 claude 都会读到的地方：

- Artifact、Workflow：在 `zshrc_fn` 的 claude 段落里 export 两个环境变量。
- bypass、ReportFindings、claude.ai 同步 skill：写进共享 settings。
- ScheduleWakeup：没有环境变量，又需要单次重开，留在 `cl` 里。
- ListAgents：哪里都不关，`cl` 也不再禁用。

前缀函数从"设标记变量、由 `cl` 解读"改为"在子 shell 里直接 unset 对应的环境变量"，这样对 `cl` 和裸 `claude` 都有效。

关键决策：

1. **export 写在 `zshrc_fn` 的 claude 段落，放在 `cl` 前面。** 理由：
   - 开关、`cl` 和前缀函数集中在同一处；
   - 测试 source 的正是这个文件，cc-probe 的 `--via` 默认也 source `~/.zshrc_fn`，测到的环境和真实 shell 一致；
   - herdr 的启动和恢复命令都是输入进交互式 zsh 的，一定会读到它。

   否决的备选：
   - 写进 `zshrc`：配置拆成两处，测试也读不到；
   - 写进 `~/.zshenv`：不在仓库里，而且会影响所有非交互的 `zsh -c` 脚本；
   - 写进 settings 的 `env` 块：这两个开关都是"任意一处为关就关"，写进去以后前缀无法重开（`AGENTS.md` 已明令禁止）。
2. **`with-artifact`、新增的 `with-workflows` 写成 `(unset VAR; "$@")`。**
   - 子 shell 里 unset 以后，子进程就继承不到这个变量，`cl` 和裸 `claude` 都适用；不能用 `env -u`，因为它运行不了 shell 函数。
   - `cl` 因此不再需要 Artifact 的分支，`CLAUDE_ARTIFACT` 标记变量删掉。
   - 否决的备选：保留标记变量。那样 `cl` 要同时处理标记和环境变量两套逻辑，而且裸 `claude` 照样无法重开。
3. **Workflow 只能靠去掉环境变量来重开**（T2）。所以：
   - `cl` 的基础 settings 去掉已经多余的 `enableWorkflows: false`；
   - 文档里 `cl --settings '{"enableWorkflows": true}'` 的写法改成 `with-workflows cl`。
4. **bypass 用 settings 的 `permissions.defaultMode: "bypassPermissions"`。** 这是唯一能同时覆盖新开和恢复两条路径的地方：权限模式没有环境变量，恢复命令又由 herdr 拼。否决的备选：
   - 自己向 herdr 上报恢复命令：要和 `herdr:claude` 抢 pane；
   - 在 PATH 里放一个 `claude` 垫片：已被用户否决。

   顺带的好处（按文档规则推断，第 5 步实测）：所有会话都是 bypass 以后，会话之间的消息直接投递。现在被 herdr 恢复成 auto 的会话，收到 bypass worker 发来的消息时要等批准，没人批就丢。
5. **同步 skill 用共享 settings 的 `syncClaudeAiSkills: false`，删除 `with-ai-skills`。**
   - 理由：它没有环境变量，又要覆盖 herdr 新开和恢复两条路径，只能写进共享 settings。写进去以后任何一层都无法再打开，`with-ai-skills` 和 `cl` 里对应的 `--settings` 项都没有意义了，一起删掉，`CLAUDE_AI_SKILLS` 标记变量也删掉。
   - 代价：所有机器、IDE、桌面 app 都没有同步 skill；已同步的文件会被移进 `.trash`；想要回来只能删掉这一项并重新下载。用户已接受（`with-ai-skills` 在 zsh history 里只出现过 1 次，同步 skill 在所有会话记录里只被调用过 1 次）。
   - 否决的备选：
     - 留在 `cl` 里：覆盖不到 herdr；
     - 用 `--setting-sources` 绕开 user settings 来单次重开：同步要求 user settings 层启用，绕开后同步也关了；
     - managed settings：要 sudo，同样无法单次重开。
6. **ReportFindings 用 settings 的 `permissions.deny`**（T5 证实工具会被整个去掉）。它不需要重开，deny 跨层叠加正好不是问题。`cl` 的 `--disallowedTools` 里同时删掉它，只保留一处定义。
7. **ListAgents 不进 deny，`cl` 的 `--disallowedTools` 也删掉它。**
   - 理由：herdr 里的多个会话靠它找到协调者和彼此（见「现状」的使用记录），deny 以后这套协作会断。会话名是自动分配的，不列出来就只能靠任务说明里写好对方的名字。`cl` 启动的主会话常当协调者，也需要它。代价约 0.4k tokens。
   - 否决的备选：
     - 写进共享 settings 的 deny（原方案）：herdr worker 失去找人能力；
     - 只在 `cl` 里继续禁用：`cl` 会话只能回复发给它的消息，不能主动找 worker；
     - 用没有文档的环境变量 `CLAUDE_CODE_HARBOR_KITE=0` 默认关、再加前缀重开：它是内部名字，随时可能改，而且会把收发整个功能一起关掉。
8. **`cl` 保留 `--dangerously-skip-permissions`。** 有两个理由：
   - 即使以后有人把 `defaultMode` 改回去，`cl` 仍然是 bypass；
   - 它还是 `--disallowedTools` 后面那个用来"截断"的 flag。

   设置了 `CLAUDE_LOOP` 时禁用列表为空，这时整个 `--disallowedTools` 都不传，避免传入空字符串。

### 数据变动

**共享 settings**（`~/.claude/settings.json` → iCloud 文件）加一个顶层键，改 `permissions` 下的两项，`allow` 不动：

```json
"syncClaudeAiSkills": false,
"permissions": {
  "allow": [ … 不变 … ],
  "deny": ["ReportFindings"],
  "defaultMode": "bypassPermissions"
}
```

- 改之前先备份：`cp -p ~/.claude/settings.json ~/.claude/settings.json.bak-$(date +%Y%m%d)`（cp 会跟随链接，复制的是文件内容）。
- 用 Edit 改链接指向的真实路径 `~/Library/Mobile Documents/com~apple~CloudDocs/zack-fair/share/settings.json`，保证 `~/.claude/settings.json` 仍然是链接；改完用 `jq empty` 校验。
- 不需要迁移。回滚就是把备份复制回去；同步 skill 回滚后要重新下载。

**环境变量**：交互式 zsh 里 export `CLAUDE_CODE_DISABLE_ARTIFACT=1`、`CLAUDE_CODE_DISABLE_WORKFLOWS=1`。

**标记变量**：删除 `CLAUDE_ARTIFACT`、`CLAUDE_AI_SKILLS`。`CLAUDE_LOOP` 保留。

### 逻辑变动

**`zshrc_fn` 的 claude 段落**

- 段首注释重写，分两层说明：
  - shell 里启动的所有 claude：环境变量关 Artifact、Workflow；共享 settings 负责 bypass、deny ReportFindings、关同步 skill；
  - `cl` 额外处理：ScheduleWakeup（`--disallowedTools`）、SessionEnd hook、`--dangerously-skip-permissions`。

  注释里保留"Artifact、Workflow 为什么不写进 settings"的说明，并补一句：Workflow 的环境变量不能被 `--settings` 覆盖。再写一句 ListAgents 有意保留，跨会话消息要用。
- 在 `CL_SESSION_LOG` 那行之前加 `export CLAUDE_CODE_DISABLE_ARTIFACT=1 CLAUDE_CODE_DISABLE_WORKFLOWS=1`。
- `cl()`：
  - jq 基础 JSON 只剩 SessionEnd hook：`-p`/`--print` 时为 `{}`，照样作为 `--settings` 传入，调用方的内联 JSON 照旧合并进去。去掉 `--arg ai_skills`；
  - 删掉 `disallowed` 数组，改成 `local -a args=(--dangerously-skip-permissions)`；没有 `CLAUDE_LOOP` 时在它前面插入 `--disallowedTools ScheduleWakeup`，保留"会吞参数"的注释；
  - 去掉 Artifact 分支，统一运行 `command claude --settings "$settings" "${args[@]}"`；
  - `DEBUG_CL` 的 `[cl] artifact: on/off` 改为打印两个环境变量的实际值，未设置时显示 `<unset>`。直接打印原值，是因为 Claude Code 把空串和 `0` 当作"不关"，换算成 on/off 容易误导。
- 前缀函数：
  - `with-artifact` 改为 `(unset CLAUDE_CODE_DISABLE_ARTIFACT; "$@")`；
  - 新增 `with-workflows`，写法相同，unset 的是 `CLAUDE_CODE_DISABLE_WORKFLOWS`；
  - 删除 `with-ai-skills`；
  - `with-loop` 不变；
  - 用法注释写明：前两个对裸 `claude` 也有效，`with-loop` 只对 `cl` 有意义。
- `fable`、`clfast`、`sonnet` 等基于 `cl` 的命令不用改。

**`tests/test_cln.zsh`**

- 文件头注释改为同时覆盖"cl 的默认参数"。
- 假 claude 额外把两个环境变量写进 `$FAKE_CLAUDE_OUT.env`（未设置时写 `<unset>`）。新增辅助函数 `claude_env VAR`，读出某个变量的值。
- 第 131 行改成检查 settings 里没有 `syncClaudeAiSkills`（它改由共享 settings 负责）。
- 第 136 行改成检查 `cl -p` 时 `CLAUDE_CODE_DISABLE_WORKFLOWS` 为 1。
- 第 142–145 行的 `with-ai-skills` 用例删掉，换成检查 `with-ai-skills` 函数不存在。实现时改为断言 `with-*` 前缀函数正好是 `with-artifact`、`with-loop`、`with-workflows` 三个：既能发现旧前缀残留，测试文件里又不出现旧名字（验收标准 9 的 `rg` 会扫 `tests/`）。
- 新增一节"默认关闭项和单次重开"，见下文「测试与验证」。

**共享 settings**：见「数据变动」。

**文档**

- `AGENTS.md` 的 claude 条目：
  - "直接运行 `claude` 不受影响"改为两层默认；
  - 前缀改为 `with-artifact`、`with-workflows`、`with-loop`，去掉 `with-ai-skills`；
  - 禁止写进 settings 的项目改为 `enableArtifact`、`enableWorkflows`、`CLAUDE_CODE_DISABLE_ARTIFACT`、`CLAUDE_CODE_DISABLE_WORKFLOWS`，`syncClaudeAiSkills` 从中删掉；
  - 写明共享 settings 里的 `syncClaudeAiSkills`、deny 和 defaultMode 对所有机器、IDE 和桌面 app 都生效；
  - 写明 ListAgents 有意保留，不要加回禁用列表。
- 瘦身笔记：
  - 开头说明第 1–8 节是 11-03、11-10 的方案和验证记录，当前配置以第 9 节为准，链接本 plan；
  - 第 1 节末尾补一句：同步 skill 自 11-20 起改写进共享 settings，单次重开已取消，链接本 plan；
  - 8.3 节：改 Workflow、ReportFindings 两行的"关法"，ListAgents 一行改为“曾经去掉，现已恢复”，理由是跨会话协作在用；在"为什么不用 `permissions.deny`"一段后补一句，说明 ReportFindings 改用 deny 及其原因（不需要重开，herdr 路径也要覆盖）；
  - 8.4 节：重开 Workflow 的检查命令改成 `--via 'with-workflows cl'`；
  - 第 9 节：
    - 标题日期和版本更新；
    - 9.1 节加上"直接运行 `claude` 或经 herdr 启动"的实测行；
    - 9.2 节加 `syncClaudeAiSkills`、`defaultMode` 和 `deny` 三行，并改写"不能有 `syncClaudeAiSkills` 和 `permissions.deny` 工具规则"的说法；
    - 9.3 节拆成"shell 里启动的所有 claude"和"只有 `cl`"两张表，同步 skill 移到共享 settings，体积改为约 3.4k，ListAgents 从表里去掉；
    - 9.4 节加上 ListAgents 有意保留；
    - 9.5 节的嵌套测量说明改为两个变量都要 `--unset`，并加上 cc-probe 需要 `NO_PROXY` 的说明。
- 实现后写 session 总结：`kb/sessions/<实现日期>-claude-lean-by-default.md`。
- `kb/known-issues.md` 加一条：herdr 恢复会话一律用 `claude --resume <id>`，`cl` 对 ScheduleWakeup 的关闭、给 `cln` 用的 SessionEnd 记录、`fable` 的模型和 effort 都会丢。写入前先按下文第 5 步核实 fable 的情况。

### 实施步骤

- [x] 1. 先写测试（BDD）：按「测试与验证」扩充 `tests/test_cln.zsh`，运行 `zsh -f tests/test_cln.zsh`，确认新用例失败、已有用例仍然通过。
- [x] 2. 改 `zshrc_fn` 的 claude 段落，再跑测试，全部通过。
- [x] 3. 备份并修改共享 settings，用 `jq empty` 校验。
- [x] 4. 用 cc-probe 验收（命令见下文），确认 `CLAUDE_CODE_DISABLE_WORKFLOWS` 在当前版本（2.1.332 或更新）仍然有效，并确认 `~/.claude/skills/synced` 里的文件已移进 `.trash`。
- [x] 5. 在真实 herdr pane 里验收：新 pane 里的环境变量、`agent start`、`claude --resume`、跨会话找人；顺带核实 fable 会话恢复后的模型。
- [x] 6. 更新文档：`AGENTS.md`、瘦身笔记、known-issues，写 session 总结，勾选本 plan 的步骤。
- [x] 7. 提交。工作区里还有不属于本任务的改动：`zshrc_fn` 里的 `co`、`ag` 两处（`## gpt`、`## antigravity`），以及 `iterm2/Data/`。用 `git add -p` 只暂存本任务的块。settings 在仓库之外，不进提交。

### 测试与验证

**单元测试**（`tests/test_cln.zsh` 新增一节，假 claude，不启动 Claude Code）：

| 用例 | 期望 |
|---|---|
| `cl` | 两个变量都是 `1`；settings 里没有 `enableWorkflows`、`syncClaudeAiSkills`；参数里有 `--disallowedTools ScheduleWakeup` 和 `--dangerously-skip-permissions`，没有 ReportFindings、ListAgents |
| `with-artifact cl` | ARTIFACT 为 `<unset>`，WORKFLOWS 为 `1` |
| `with-workflows cl` | WORKFLOWS 为 `<unset>`，ARTIFACT 为 `1` |
| `with-artifact with-workflows cl` | 两个都是 `<unset>` |
| `with-artifact claude`、`with-workflows claude`（直接调用假 claude） | 对应的变量为 `<unset>` |
| `with-artifact cl` 之后，在当前 shell 里 | 变量仍是 `1`（前缀只影响子 shell） |
| `with-loop cl` | 参数里没有 `--disallowedTools`，`--dangerously-skip-permissions` 仍在 |
| `cl -p hi` | WORKFLOWS 为 `1`（替换原第 136 行） |
| `with-ai-skills` | 函数不存在（替换原第 142–145 行） |

**cc-probe 验收**：

- 用交互模式，每条都加 `--interactive --env NO_PROXY=127.0.0.1,localhost`。settings 的 `env` 里有 `HTTPS_PROXY`，不加 `NO_PROXY` 时发往本地假 API 的请求会走代理返回 502，cc-probe 等不到请求而超时（2026-11-20 实测）。
- 在当前会话里运行时，进程环境里还没有新的 export，所以一律用 `--via`。它会 source `~/.zshrc_fn`，相当于新开的 shell。
- 报告头一行的 `permission …` 显示权限模式。
  - **2026-12-01 实测更正**：2.1.332 的请求里不再有 "While bypass permissions mode is active" 段落，bypass 和 default 都显示 `permission -`，只有 auto 能认出来。所以第 1、2、4 条的 bypass 改由第 5 步的真实状态栏确认；cc-probe 这边用 `claude-in-chrome` skill 作间接证据（它只在非 bypass 模式下出现，2.1.321 的旧基线也是如此）。

| 验收标准 | 命令（省略公共参数） | 期望 |
|---|---|---|
| 1 | `--via claude --expect-absent Artifact --expect-absent Workflow --expect-absent ReportFindings --expect-absent 'anthropic-skills:*' --expect-present ListAgents --expect-present Bash` | 通过；`permission bypass permissions`；记下总数 |
| 2 | `--via 'claude --dangerously-skip-permissions' --save herdr-after.json`，与旧的 `claude-bypass.json` 做 `cc-probe diff` | 只少了 Artifact、Workflow、ReportFindings 和同步 skill；总数约 25k |
| 4 | `--via cl --expect-present ListAgents --expect-absent ScheduleWakeup --save cl-after.json`，与旧的 `cl.json` 做 diff；再加上笔记 9.5 节里的复查命令 | 只多了 ListAgents，其余只有版本带来的差异；总数约 23.2k |
| 5 | `--via 'with-artifact cl' --expect-present Artifact --expect-absent Workflow`；`--via 'with-workflows cl' --expect-present Workflow --expect-absent Artifact`；`--via 'with-artifact claude' --expect-present Artifact`；`--via 'with-workflows claude' --expect-present Workflow`；`--via 'with-loop cl' --expect-present ScheduleWakeup --expect-absent Workflow` | 全部通过 |
| 6 | `--via 'claude --permission-mode auto'` | `permission auto` |

**herdr 实机验收**（验收标准 2、3、8）：

- 先用 `agent-inspect-session.sh` 看当前会话的 context 占用，超过 40% 就用 herdr skill 开一个 sonnet 的新 tab 来做。
- 新开 pane，`echo $CLAUDE_CODE_DISABLE_ARTIFACT $CLAUDE_CODE_DISABLE_WORKFLOWS`，应输出 `1 1`。
- 在新 pane 里运行 `herdr agent start --kind claude`（参数照 herdr skill），用 `herdr pane read` 看状态栏是 bypass，再在会话里确认没有 Artifact、Workflow 工具和 `anthropic-skills:*`。
- 新 pane 里输入 `claude --resume <某个已结束的会话 id>`，这和 herdr 恢复时输入的命令相同，确认状态栏是 bypass。
- 跨会话找人：再开一个 herdr agent 和一个 `cl` 会话，让其中一个调用 ListAgents 找到另一个并发一条消息，确认对方直接收到、没有弹出批准对话框。
- 可选：完整测一次 herdr 恢复。用独立的 session（`herdr --session lean-test` 开一个 pane 跑 claude，`herdr session stop lean-test`，再启动），不要动正在用的 session。fable 的模型是否保留可以在这一步一起看。

**验收标准 7**：`zsh -f tests/test_cln.zsh` 全部通过。

**验收标准 9**：`rg 'with-ai-skills|CLAUDE_AI_SKILLS|CLAUDE_ARTIFACT|enableWorkflows": true' AGENTS.md zshrc_fn tests/` 没有命中；瘦身笔记第 9 节和 8.3、8.4 节人工核对一遍。笔记第 1–7 节是带日期的历史方案和验证记录，不改写。

### 风险与待定

- **bypass 对所有读取共享 settings 的地方都生效**：直接运行的 `claude`、脚本里的 `claude -p`、IDE、桌面 app、所有机器，以及加载用户设置的 Agent SDK 程序。用户已接受。要临时退出 bypass，用 `--permission-mode`。
- **会话之间的消息不再需要批准**（根据文档推断）：所有会话都是 bypass 以后，任何一个本机会话发来的消息都会被直接投递，接收方不经确认就照着做。ListAgents 开着，能找到的会话也更多。用户已接受；要收紧时可以把 `crossSessionInbound` 设成 `hold`，代价是每条消息都要人工批准。（12-01：`cl` ↔ herdr 会话、herdr ↔ herdr 会话之间实测直接投递，没有批准对话框。）
- **同步 skill 一旦写进共享 settings 就是全局的**：所有机器、IDE、桌面 app 同时失去它们，本机已同步的文件下次启动时移进 `.trash`，`cleanupPeriodDays` 后删除。已经加载了同步 skill 的运行中会话，之后也可能运行不了它们。要恢复只能删掉这一项并重新下载。
- **桌面 app 和网页版的 code review 会受影响**。源码里只有这两处会让 code review 用 ReportFindings，deny 之后 review 结果改为纯文本，不再渲染成卡片。这是推测，没有实测。
- **已经打开的 shell 没有新的 export**：在里面直接运行的 `claude` 会是 bypass、没有同步 skill，但仍带 Artifact 和 Workflow，要开新 pane 或 `source ~/.zshrc`。herdr 恢复时会新建 pane，不受影响。
- **环境变量会被子进程继承**：会话里再启动的 claude（包括在会话里跑 cc-probe 而不用 `--via`）也是精简的。要测完全没精简的 claude，用 `--unset` 去掉两个变量。用 `with-*` 启动的会话，子进程同样继承不到被 unset 的变量。
- **`CLAUDE_CODE_DISABLE_WORKFLOWS` 只在 2.1.321 上实测过**，2.1.332 的二进制里仍有这个名字，第 4 步要实测复核。以后升级若改了名字，Workflow 会悄悄回来；笔记 9.5 节的复查命令能发现这一点。（12-01：2.1.332 上实测有效。）
- **"恢复时权限模式取自 `defaultMode`"是根据现象推断的**，第 5 步用真实的 `claude --resume` 核实。（12-01：只对 bypass 成立，见「现状」里的更正。）
- **每台机器第一次以 bypass 启动时会弹 “Make auto mode your default permission mode?”**（12-01 实测发现，plan 里原来没有）。默认选中 Yes，herdr 把这个状态报告成 `idle`，`agent prompt` 的 Enter 会选中 Yes。已登记到 `kb/known-issues.md`，本机已选 No。
- **herdr 恢复照旧会丢 `cl` 和 `fable` 自带的参数**，详见「不做的事」。其中 SessionEnd 记录丢失的后果是：被 herdr 恢复过的 `cl` 会话退出时不会记进 `CL_SESSION_LOG`，`cln` 不传 ID 时可能接上更早的会话（stderr 会显示接的是哪个）。这一条登记到 known-issues。（12-01 实测：`fable` 恢复后模型保留，effort 退回 settings 的 xhigh。）
- **herdr 的 fable 派发不设置 `CLAUDE_CODE_DISABLE_ADVISOR_TOOL`**，`fable` 函数会设置它。这个差异原本就存在，这次不处理。
