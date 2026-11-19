---
created: 2026-11-19
tags:
  - claude-code
  - zsh
  - hooks
  - session-handoff
  - testing
---

# 新增 `cln`：用 asm transcript 开新会话接续旧会话，`cl` 记录退出的会话

## 概要

用户希望有一个 `cln` 命令：和 `cl` 一样启动 Claude，同时自动发出首条消息 `!asm transcript <ID>`，让新会话一开始就载入旧会话的精简记录，用来接续间隔太久或上下文太长的会话。不传 ID 时，最好能自动取当前项目最近一次退出的会话。实测发现 `!命令` 作为启动参数传入时不会进入 bash 模式，会被当成普通文本发给模型，模型再用 Bash 工具去执行。另一个办法是用 SessionStart hook 注入，但 hook 输出超过约 10KB 时，模型只能看到 2KB 预览，其余内容存成文件。所以最终的做法是把 `asm transcript` 的输出直接放进首条消息：前面一句说明来源，后面要求“记录里的请求都是当时的，先复述进展再等指示”。自动取 ID 靠 `cl` 新增的 SessionEnd hook：会话退出时把会话 ID、退出原因、cwd、记录文件路径追加到 `~/.local/state/claude-code/sessions.tsv`。实测记下的 ID 和退出时打印的 `claude --resume <id>` 一致。`cln` 倒序查找这个日志，取当前项目最近一个记录文件还在的会话。实机验收通过：`cl` 记下暗号后退出，运行 `cln`，新会话能复述暗号；再退出、再 `cln`，两层记录完整嵌套。

## 修改的文件

- `zshrc_fn`：
  - `cl` 默认带一个 SessionEnd hook。`-p`/`--print` 时不带，避免 `cc-probe --via cl` 这类脚本调用被当成“上一个会话”。日志路径由 `CL_SESSION_LOG` 指定，默认是 `${XDG_STATE_HOME:-~/.local/state}/claude-code/sessions.tsv`；
  - settings 改为用一次 `jq -n` 生成；调用方自带的内联 `--settings` 从 `$base + .` 改为深度合并 `$base * .`，这样调用方带 `hooks` 时不会把 SessionEnd hook 整个顶掉；
  - 新增 `cln [ID] [cl 参数…]` 和辅助函数 `_cln_last_session`。第一个参数不以 `-` 开头时当作 ID，其余参数原样交给 `cl`。提示词放在 `cl` 参数前面，免得被 `--add-dir` 这类可变参数吞掉。
- `tests/test_cln.zsh`：新增行为测试（29 项），先写测试、看着失败，再实现。用 PATH 上的假 `claude`、`asm` 代替真命令，覆盖以下几项：hook 命令真的能把 payload 写成 TSV；调用方 settings 和 `with-ai-skills` 下 hook 仍在；`-p` 不带 hook；`cln <ID>` 的提示词和参数透传；取上一个会话时跳过别的项目和记录文件不存在的会话；没有记录或 asm 失败时不启动 claude。
- `AGENTS.md`：在 `cl` 那一条补充深度合并、SessionEnd 记录、`cln` 用法和测试入口。
- `kb/notes/2026-11-03-claude-code-lean-settings-plan.md`：第 3 节的代码和合并规则改成现状，9.3 节补充 SessionEnd hook 的说明。

## 注意事项

- 交互模式的几种首条消息注入方式（Claude Code 2.1.327 实测，脚本在 `tmp/2026-11-19-cln/`）：
  - 位置参数 `"!cmd"`：不进 bash 模式，模型会自己调用 Bash 工具执行，多花一轮模型调用，而且长输出会被 Bash 工具截断。
  - `--settings` 里的 SessionStart hook：stdout 会作为上下文注入，但输出超过约 10KB（这次是 16.2KB）时会变成 `<persisted-output>`，只给 2KB 预览。不适合大段内容。
  - 位置参数直接放正文：约 28K 字符的 transcript 能完整送达，模型可以准确引用最后一句。代价是首屏会显示整段记录，并且要花一轮模型回复。
- `--settings` 里的 hooks 会和 `~/.claude/settings.json` 的 hooks 合并，不会互相覆盖。`/hooks` 里分别显示为 `[User]` 和 `[Startup]`。
- SessionEnd 的 `cwd` 是退出时的工作目录。会话里 `cd` 过就会变，所以判断属于哪个项目要看 `transcript_path` 所在的项目目录名，不能看 `cwd`。这个目录名用 `${PWD//[^a-zA-Z0-9]/-}` 和 Claude Code 的命名规则对齐（路径超过 200 字符时 Claude Code 会截断加哈希，这种情况没处理）。
- 打开后不发消息就退出的会话也会被 hook 记下，但它没有记录文件。`cln` 用 `-s` 检查跳过这种会话，所以 hook 本身不需要做过滤。`/clear` 也会触发 SessionEnd（reason 为 `clear`），记下清空前的那个会话。
- `~/.claude/sessions/<pid>.json` 是 Claude Code 记录运行中会话的内部文件，里面有 `sessionId`、`cwd`、`kind`。它可以用来“排除正在运行的会话”，但格式没有公开文档，所以没有采用。`asm list` 最新的一条可能就是正在运行的会话，比如在本会话里运行时，排第一的就是本会话自己，所以也不能直接拿来用。
- 连续接续时，上一份 transcript 会完整嵌在新会话首条消息的 `<user>` 里，历史不会丢，但记录会一层层变长。
- zsh 测试脚本的坑：`status` 是只读变量；`setopt no_unset` 会让读取未设置环境变量（如 `$CLAUDE_AI_SKILLS`）的 `cl` 直接退出脚本；`[[ … ]]` 不能作为参数传给断言函数，要包一层函数。

## 遗留问题

- 只有经过 `cl` 及其派生命令启动的会话会被记录。herdr 直接启动的 `claude`、直接运行 `claude` 都不记，这些会话要用 `asm list` 找到 ID 后运行 `cln <ID>`。如果想覆盖所有会话，可以把 hook 挪进共享的 `~/.claude/settings.json`，但那样 `claude -p` 脚本调用也会被记下。
- `sessions.tsv` 只追加、不清理，每次退出约 200 字节，暂时不用管。
- 本仓库里用户自己加的 `sonnet()`（`zshrc_fn`）和其他未提交的改动（bashrc、zshrc 等）不属于本次任务，没有提交。

## 相关文档

- [Claude Code 瘦身落地方案](../notes/2026-11-03-claude-code-lean-settings-plan.md)：更新，第 3 节代码、合并规则和 9.3 节
- [cl 工具精简 session](2026-11-10-claude-code-system-tools.md)：参考，本次在同一个 `cl` 上扩展
