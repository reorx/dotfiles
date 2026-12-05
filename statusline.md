# Claude Code status line 现状

描述本机 Claude Code 底部状态栏显示什么、数据从哪来、改动时要守住什么。按 2026-12-03 的脚本整理（Claude Code 2.1.333）。内容与脚本不一致时以脚本为准。

## 文件位置

脚本和测试**不在本仓库**，在 iCloud 共享目录 `~/Library/Mobile Documents/com~apple~CloudDocs/zack-fair/share/`，该目录没有 git，改了没有历史可回退。

| 文件 | 作用 |
|---|---|
| `statusline-command.sh` | 脚本本体（zsh）。`~/.claude/statusline-command.sh` 是指向它的 symlink |
| `test_statusline_line.py` | 第一行、额度、单次刷新开销的行为测试 |
| `test_statusline_cache.py` | 第二行缓存部分的行为测试 |
| `settings.json` | `~/.claude/settings.json` 链接到它，多台机器共用 |

`settings.json` 里的配置：

```json
"statusLine": {
  "type": "command",
  "command": "zsh -f /Users/reorx/.claude/statusline-command.sh",
  "padding": 0,
  "refreshInterval": 15
}
```

## 显示样例

固定输出两行（路径和分支名为示意）：

```
~/Code/myproject/docs feature-branch Opus 5.5 (high) 0% · running 1h04m
cache ○ cold · quota left 5h --, 7d 16% ↻3d19h
```

缓存是热的时候，第二行类似：

```
cache ● 1h 38m, hit 91% · quota left 5h 62%, 7d 3% ↻3d01h
```

分隔规则：`·` 分隔两组内容，组内用 `, `。第一行的路径、分支、模型、推理档位、上下文之间只用空格。

## 第一行：路径、分支、模型、推理档位、上下文、轮次计时

| 段 | 含义 | 来源 | 显示规则 | 颜色 |
|---|---|---|---|---|
| `~/Code/myproject/docs` | 当前目录 | stdin `cwd` | 完整路径，`$HOME` 缩写为 `~` | 青 |
| `feature-branch` | git 分支 | 向上找最近的 `.git`，直接读 `HEAD` 文件 | 支持 worktree；detached HEAD 或不在仓库里时不显示 | 品红 |
| `Opus 5.5` | 模型 | `model.display_name` | | 暗淡 |
| `(high)` | 推理档位（effort） | `effort.level`：`low`、`medium`、`high`、`xhigh`、`max` | 紧跟模型名；当前模型不支持 effort 时没有这个字段，不显示 | 暗淡 |
| `(Explanatory)` | 输出风格 | `output_style.name` | 仅非 `default` 时显示 | 暗蓝 |
| `0%` | 上下文**已用**百分比 | `context_window.used_percentage` | 缺字段时不显示 | 黄 |
| `running 1h04m` / `last 45s` | 轮次计时 | 解析 `transcript_path` | 见下 | 标签暗淡，时长灰 |

### 轮次计时

脚本读 transcript 最后 4000 行，按最后一个事件决定显示什么：

| 最后事件 | 显示 |
|---|---|
| 用户消息，或后台任务通知（`<task-notification>`） | `running <距最后一条用户消息的时间>` |
| `system` / `turn_duration` | `last <Claude Code 记录的本轮时长>` |
| 中断（`[Request interrupted…`） | `last <从提问到中断的时间>` |

- tool result、`isMeta`、`isCompactSummary` 的条目不算用户消息。
- 后台任务通知让状态回到 `running`，但时间仍从最后一条用户消息算起。
- 时长格式：`45s`、`2m05s`、`1h05m`、`1d02h`。
- 轮次开始（running）或结束（last）超过 8 小时，追加本地时间：`(on 11-19 21:30)`。
- 没有 transcript 或没有可识别事件时，整段不显示。

## 第二行：prompt 缓存、订阅额度

### 缓存（主对话的 prompt cache）

来自 stdin 的 `prompt_cache`。这个字段出现之前（第一次 API 响应之前）整组不显示，缺哪个子字段就跳过哪一项。

| 状态 | 样例 | 颜色 |
|---|---|---|
| 热 | `cache ● 1h 38m, hit 91%` | 绿；剩余时间不足 TTL 的 20% 时黄 |
| 冷 | `cache ○ cold, next message re-caches 82k tokens, last miss: tools changed` | 红 |

- `1h 38m` 是两个值：TTL 档位 `1h`（或 `5m`），加剩余时间 `38m`。**不是 1 小时 38 分钟**。刚写入时会出现 `1h 60m`。
- `hit 91%` 是缓存命中率（`hit_ratio`）。
- `warm` 为真但已经过了 `expires_at`，按冷处理。
- 冷状态后面两项都可能缺失，只剩 `cache ○ cold`。
- 多个 miss 原因用 ` + ` 连接。

### 订阅额度

来自 `rate_limits.five_hour` 和 `rate_limits.seven_day`。百分比是**剩余**额度（与第一行的上下文百分比相反）。

- `5h` 总是显示；没有数据时是 `--`（会话刚开始，或窗口刚重置）。
- `7d` 有数据才显示。
- 剩余 ≤20% 时百分比变橙色，否则灰色。
- `↻3d19h` 是距额度重置的时间。`5h` 仅在剩余 ≤20% 时显示；`7d` 在剩余 ≤20% 或距重置 ≤3 天时显示。
- 重置时间 ≤2 天时倒计时为青色，否则灰色。

## 改脚本时要守住的约束

- **稳定状态下一次刷新只能启动一个 `jq` 进程，不能启动 `git`。** 旧版 sh 脚本每次启动约 80 个进程，几十个会话同时刷新时占掉 2–3 个 CPU 核，load average 冲到 50 以上。时间、文件 stat、日期解析、git 分支都用 zsh 内建或直接读文件。`test_statusline_line.py` 的 `Cost` 用例检查这一点。
- 解释器是 `zsh -f`（不加载 rc 文件）。
- transcript 解析结果缓存在 `${TMPDIR}/claude-statusline/`，文件的 inode、大小、mtime 变了才重新解析（这时会多启动 `tail` 和 `jq`）。
- 测试用的环境变量：`STATUSLINE_NOW` 固定时钟，`STATUSLINE_CACHE_DIR` 隔离缓存。
- 脚本改动经 iCloud 同步，会影响共用这份配置的其他机器。

## 验证

在共享目录里执行（2026-12-03 实跑 43 + 14 个用例全部通过）：

```sh
python3 test_statusline_line.py
python3 test_statusline_cache.py
```

手动渲染一次：

```sh
echo '{"cwd":"/tmp","model":{"display_name":"Opus 5.5"},"effort":{"level":"high"},"context_window":{"used_percentage":22}}' \
  | zsh -f ~/.claude/statusline-command.sh
```

## Codex 和 AGY 的对应实现

2026-12-03 两个 agent 参照本文档各做了一份，本机用真实会话看过两行都能显示。上文描述的仍然只是 Claude Code；改了布局、颜色或规则后，这两份不会自动跟着变。

| | Codex CLI（0.173.0） | Antigravity CLI（1.5.23） |
|---|---|---|
| 脚本 | `~/Library/Mobile Documents/com~apple~CloudDocs/_codex/statusline.py`，作为常驻 MCP server 运行 | `~/.gemini/antigravity-cli/statusline.sh` |
| 配置 | `~/.codex/config.toml`：`features` 的 `tui_extensions_statusline`、`tui.status_line_provider`、`mcp_servers.claude-style-statusline` | `~/.gemini/antigravity-cli/settings.json` 的 `statusLine` |
| 范围 | 经 iCloud 同步到其他机器（其他机器未实测） | 只在本机 |
| 模型 | 模型名后附推理档位，例如 `GPT-6.2-Sol (high)` | |
| 缓存组 | `cache hit N%, 30m00s since last`，读不到最近一次请求的命中率时标 `overall` | 只有命中率 `cache hit N%` |
| 其他差异 | 没有输出风格 | 没有输出风格；轮次时长是推算值；只在状态变化时刷新，空闲时时间不走 |

两个 CLI 的 `/statusline` 都是内置命令，**不能在后面写任务描述**：Codex 把文字当成状态栏项目名并报错；AGY 会把整段文字存成状态栏命令，交给 `sh` 执行。

行为测试目前只在 gitignore 的 `tmp/2026-12-03-statusline/{codex,agy}/` 里。

### 缓存时间的显示规则

有缓存过期时间时，显示距过期的剩余时间。拿不到过期时间时，改用正计时，并标明起点。已知缓存写入时间，可以显示距写入经过了多久。只有消息时间时，就显示距最近一条助手消息发完经过了多久。

Codex 的 `30m00s since last` 表示最近一条助手消息在 30 分钟前发完。每条新助手消息发完后重新计时。这个时间可作为续聊时机的参考，缓存是否仍可命中由下一次请求确认。

## 已知问题

**`/compact` 之后空闲的会话仍显示 `running`，时间一直增长。** `/compact` 写进 transcript 的命令记录和命令输出是普通的 `user` 条目（没有 `isMeta`），脚本把它们当成了新提问。上面第一个样例就是这种情况：用样例对应的 transcript 复现过，计时起点是 `<local-command-stdout>Compacted…` 那一条。

按同样的判断逻辑，其他本地斜杠命令如果写入同类条目也会触发，这是推测，没有逐个实测。**读状态栏判断会话是否在忙时，不要只看 `running`。** 跟踪条目见 `kb/known-issues.md`。
