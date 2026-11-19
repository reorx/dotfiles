#!/bin/zsh -f
# cl 的 SessionEnd 记录和 cln 的行为测试。
# 用假的 claude、asm 替换真命令，不会启动 Claude Code。
# 运行：zsh -f tests/test_cln.zsh

emulate -L zsh
setopt pipe_fail

repo=${0:A:h:h}
source $repo/zshrc_fn

tmp=$(mktemp -d)
trap 'rm -rf $tmp' EXIT

# 假 claude：把参数用 NUL 分隔写进 $FAKE_CLAUDE_OUT
# 假 asm：asm transcript <id> 输出一段假记录；id 是 missing 时失败
mkdir -p $tmp/bin
cat > $tmp/bin/claude <<'EOF'
#!/bin/zsh -f
print -rn -- "${(pj:\0:)@}" > $FAKE_CLAUDE_OUT
EOF
cat > $tmp/bin/asm <<'EOF'
#!/bin/zsh -f
[[ $1 == transcript && $2 != missing ]] || { print -r -- "asm: no session $2" >&2; exit 1 }
print -r -- "<transcript session_id=\"$2\">FAKE-BODY-$2</transcript>"
EOF
chmod +x $tmp/bin/*
path=($tmp/bin $path)

# 假 tty：输出 $FAKE_TTY；为空时像不在终端里一样失败
FAKE_TTY=
function tty() {
    [[ -n $FAKE_TTY ]] || { print -r -- "not a tty"; return 1 }
    print -r -- $FAKE_TTY
}

export FAKE_CLAUDE_OUT=$tmp/claude-args
CL_SESSION_LOG=$tmp/state/sessions.tsv

project=$tmp/proj
mkdir -p $project
transcripts=$tmp/projects/${project//[^a-zA-Z0-9]/-}
other_transcripts=$tmp/projects/-somewhere-else
mkdir -p $transcripts $other_transcripts

failures=0
function check() {
    local desc=$1
    shift
    if "$@"; then
        print -r -- "ok   $desc"
    else
        print -r -- "FAIL $desc"
        (( failures++ ))
    fi
    return 0
}

function reset_run() {
    rm -f $FAKE_CLAUDE_OUT
    : > $tmp/stderr
}

# 读出假 claude 收到的参数
function claude_args() {
    reply=()
    [[ -e $FAKE_CLAUDE_OUT ]] || return 0
    reply=("${(@ps:\0:)$(<$FAKE_CLAUDE_OUT)}")
}

function claude_settings() {
    claude_args
    local i=${reply[(i)--settings]}
    print -r -- ${reply[i+1]}
}

function args_contain() { claude_args; (( ${reply[(Ie)$1]} )) }
function prompt_contains() { claude_args; [[ -n ${(M)reply:#*$1*} ]] }
function prompt_lacks() { ! prompt_contains $1 }
function claude_not_called() { [[ ! -e $FAKE_CLAUDE_OUT ]] }
function stderr_contains() { [[ $(<$tmp/stderr) == *$1* ]] }
function stderr_lacks() { ! stderr_contains $1 }
function is_unix_seconds() { [[ $1 == <1000000000-> ]] }

# 往记录文件追加一行：时间、会话 ID、退出原因、目录、记录文件路径、终端
# 不传终端时只写前 5 列，和加入终端列之前的旧记录一样
function log_session() {
    mkdir -p ${CL_SESSION_LOG:h}
    local line="$1	$2	prompt_input_exit	$3	$4"
    [[ -n ${5:-} ]] && line+="	$5"
    print -r -- "$line" >> $CL_SESSION_LOG
}

# 用 cl 生成的 hook 处理一次 SessionEnd，返回新写入那行的各列（reply）
function run_session_end_hook() {
    local hook
    hook=$(claude_settings | jq -r '.hooks.SessionEnd[0].hooks[0].command')
    jq -nc --arg t "$transcripts/aaa.jsonl" --arg cwd "$project/sub" \
        '{session_id: "aaa", transcript_path: $t, cwd: $cwd, hook_event_name: "SessionEnd", reason: "prompt_input_exit"}' \
        | sh -c "$hook"
    local line=$(tail -1 $CL_SESSION_LOG)
    reply=("${(@ps:\t:)line}")
}

# --- cl 的 SessionEnd hook ---

reset_run
FAKE_TTY=/dev/ttysA cl 2>$tmp/stderr
hook=$(claude_settings | jq -r '.hooks.SessionEnd[0].hooks[0].command')
check "cl 带上 SessionEnd hook" [ -n "$hook" -a "$hook" != null ]

run_session_end_hook
fields=("${reply[@]}")
check "hook 把会话 ID 记进日志" [ "${fields[2]}" = aaa ]
check "hook 记下退出原因" [ "${fields[3]}" = prompt_input_exit ]
check "hook 记下记录文件路径" [ "${fields[5]}" = "$transcripts/aaa.jsonl" ]
check "hook 记下的时间是 Unix 秒" is_unix_seconds "${fields[1]}"
check "hook 记下启动 cl 时所在的终端" [ "${fields[6]:-}" = /dev/ttysA ]

reset_run
cl 2>$tmp/stderr
run_session_end_hook
check "不在终端里启动时，终端列留空，其他列照常" [ "${reply[2]}" = aaa -a -z "${reply[6]:-}" ]
rm -f $CL_SESSION_LOG

reset_run
cl --settings '{"fastMode": true}' 2>$tmp/stderr
check "调用方自带 settings 时保留 SessionEnd hook" \
    [ "$(claude_settings | jq -r '.hooks.SessionEnd | length')" = 1 ]
check "调用方自带的 settings 仍然生效" [ "$(claude_settings | jq -r .fastMode)" = true ]
check "默认仍关闭同步 skill" [ "$(claude_settings | jq -r .syncClaudeAiSkills)" = false ]

reset_run
cl -p hi 2>$tmp/stderr
check "cl -p 是脚本调用，不带 SessionEnd hook" [ "$(claude_settings | jq -r 'has("hooks")')" = false ]
check "cl -p 仍关闭 Workflow" [ "$(claude_settings | jq -r .enableWorkflows)" = false ]

reset_run
cl --print hi 2>$tmp/stderr
check "cl --print 也不带 SessionEnd hook" [ "$(claude_settings | jq -r 'has("hooks")')" = false ]

reset_run
with-ai-skills cl 2>$tmp/stderr
check "with-ai-skills 不再关闭同步 skill" [ "$(claude_settings | jq -r 'has("syncClaudeAiSkills")')" = false ]
check "with-ai-skills 仍带 SessionEnd hook" [ "$(claude_settings | jq -r '.hooks.SessionEnd | length')" = 1 ]

# --- cln 指定会话 ID ---

cd $project

reset_run
cln abc123 2>$tmp/stderr
check "cln <ID>：首条消息里有导出的记录" prompt_contains 'FAKE-BODY-abc123'
check "cln <ID>：首条消息里有会话 ID" prompt_contains '会话（abc123）'
check "cln <ID>：首条消息要求先复述进展再等指示" prompt_contains '等我的指示'
check "cln <ID>：仍走 cl（带 bypass 权限）" args_contain --dangerously-skip-permissions

reset_run
cln abc123 --model sonnet 2>$tmp/stderr
check "cln <ID> 后面的参数原样交给 cl" args_contain sonnet

reset_run
if cln missing 2>$tmp/stderr; then rc=0; else rc=$?; fi
check "cln：asm 导出失败时返回非零" [ $rc -ne 0 ]
check "cln：asm 导出失败时不启动 claude" claude_not_called

# --- cln 不传 ID：用当前项目最近退出的会话 ---

reset_run
if cln 2>$tmp/stderr; then rc=0; else rc=$?; fi
check "cln：没有任何记录时返回非零" [ $rc -ne 0 ]
check "cln：没有任何记录时不启动 claude" claude_not_called
check "cln：没有记录时提示用 asm list 找 ID" stderr_contains 'asm list'

for f in $transcripts/old.jsonl $transcripts/new.jsonl $other_transcripts/other.jsonl; do print "{}" > $f; done
log_session 100 old $project $transcripts/old.jsonl
log_session 200 new $project/sub $transcripts/new.jsonl
log_session 300 empty $project $transcripts/empty.jsonl
log_session 400 other /somewhere/else $other_transcripts/other.jsonl

reset_run
cln 2>$tmp/stderr
check "cln：取当前项目最近一个留有记录的会话" prompt_contains 'FAKE-BODY-new'
check "cln：跳过没有留下记录文件的会话" prompt_lacks 'FAKE-BODY-empty'
check "cln：跳过其他项目的会话" prompt_lacks 'FAKE-BODY-other'
check "cln：在 stderr 说明接续的是哪个会话" stderr_contains new

reset_run
cln --model sonnet 2>$tmp/stderr
check "cln --flag：不把 flag 当成 ID，自动取上一个会话" prompt_contains 'FAKE-BODY-new'
check "cln --flag：flag 原样交给 cl" args_contain sonnet

# --- cln 不传 ID：优先取本终端最近退出的会话 ---
# 场景：本终端（ttysA）退出后、运行 cln 前，同项目另一个终端（ttysB）的会话退出或 /clear 了

for f in $transcripts/mine-old.jsonl $transcripts/mine.jsonl $transcripts/theirs.jsonl \
    $other_transcripts/mine-other.jsonl; do print "{}" > $f; done
log_session 500 mine-old $project $transcripts/mine-old.jsonl /dev/ttysA
log_session 600 mine $project $transcripts/mine.jsonl /dev/ttysA
log_session 700 mine-empty $project $transcripts/mine-empty.jsonl /dev/ttysA
log_session 800 theirs $project $transcripts/theirs.jsonl /dev/ttysB
log_session 900 mine-other /somewhere/else $other_transcripts/mine-other.jsonl /dev/ttysA

reset_run
FAKE_TTY=/dev/ttysA cln 2>$tmp/stderr
check "cln：本终端有记录时取本终端最近的会话" prompt_contains 'FAKE-BODY-mine<'
check "cln：不被同项目其他终端更晚退出的会话抢走" prompt_lacks 'FAKE-BODY-theirs'
check "cln：本终端里也跳过没有留下记录文件的会话" prompt_lacks 'FAKE-BODY-mine-empty'
check "cln：本终端里也跳过其他项目的会话" prompt_lacks 'FAKE-BODY-mine-other'
check "cln：命中本终端时不提示改用项目记录" stderr_lacks '本终端没有'

reset_run
FAKE_TTY=/dev/ttysC cln 2>$tmp/stderr
check "cln：本终端没有记录时退回本项目最近的会话" prompt_contains 'FAKE-BODY-theirs'
check "cln：退回项目记录时在 stderr 说明" stderr_contains '本终端没有'

reset_run
cln 2>$tmp/stderr
check "cln：不在终端里运行时取本项目最近的会话" prompt_contains 'FAKE-BODY-theirs'

print
if (( failures )); then
    print -r -- "$failures 项失败"
    exit 1
fi
print -r -- "全部通过"
