#!/usr/bin/env bash
# 启动 icode，并把它所在的 zellij Tab 名改成工作目录的末级名（超长截断）。
#
# 覆盖三条启动路径：layouts/icode.kdl（Alt+i）、aw、以及 ~/.config/zellij/tools/icode.zsh 里的 icode()
# 函数（手敲 icode）。启动时先按 $PWD 设一次名；之后会话切换导致的目录变化由
# tools/icode-tab-hook.sh 通过 iCode hook 推送（本脚本导出的 ZI_TAB_ID 就是通道）。
#
# 为什么不用 zjstatus 的 {focused_pane_title} 直接显示 iCode 的终端标题：
# iCode 写进 OSC 0/2 的是整条绝对路径，实测 80 列终端上 zjstatus 的溢出处理会把 mode 和
# 整排 Tab 一起裁掉；而且 layouts 里带 `name=` 的 pane 不会采纳 OSC 标题（0.46 实测）。
set -u

# 公共逻辑（取名、会话匹配）与 aw 共用，见 tools/agent-workspace-lib.sh。
. "$(dirname "${BASH_SOURCE[0]}")/agent-workspace-lib.sh"

# 显式名字优先：aw 在重名时会传 `git-ai-2` 这种名字，不能再被末级目录名覆盖。
label=${ICODE_TAB_NAME:-$(icode_tab_label "${ICODE_TAB_CWD:-$PWD}")}

# 认领自己所在的 Tab：list-panes 的 is_focused 只是「在所在 Tab 内聚焦」，
# 两个 Tab 的终端 pane 会同时为 true（实测），所以改用 list-tabs 的 active 标记。
# 布局路径（Alt+i / aw）里本脚本和新 Tab 几乎同时启动，给 0.3s 让焦点落定，可用 ICODE_TAB_SETTLE 调。
tab_id=
if [ -n "${ZELLIJ:-}" ] && command -v jq >/dev/null 2>&1; then
    sleep "${ICODE_TAB_SETTLE:-0.3}"
    tab_id=$(zellij action list-tabs --json 2>/dev/null |
        jq -r '.[] | select(.active) | .position' 2>/dev/null |
        head -n 1)
fi

if [ -n "$tab_id" ]; then
    zellij action rename-tab -t "$tab_id" "$label" >/dev/null 2>&1 || true
    # 给 iCode hook 用：hook 进程继承这个环境变量，会话切目录后就地改名
    export ZI_TAB_ID="$tab_id"
fi

# ── 自动恢复本目录最近的一条会话 ──────────────────────────────────────────────
# 裸启动（`icode` 不带任何参数）时，按「最长匹配」找会话：目录完全一致优先，其次最近
# 的祖先目录（从 picket-code/website 启动命中 website 而不是 picket-code）。
# 判定条件刻意保守——只要带了参数就一律不插手，免得覆盖显式意图：
#   - `-s/--session`：要恢复哪条由你定
#   - `-C/--workdir`、`--workspace`：目录由参数决定，不是 $PWD
#   - 任何选项（`-m`、`-a`、`--help` …）或子命令（run / agent / serve …）
#   - ICODE_TAB_RESUME=0：临时关掉自动恢复（`aw --new` 就是这么传的）
# 命中已被别的窗口打开的会话时不拦截：继续传 -s，由 iCode 弹「接管」对话框。
if [ "$#" -eq 0 ]; then
    set -- $(aw_resume_args "${ICODE_TAB_CWD:-$PWD}")
fi

if [ -n "${ICODE_TAB_PRINT_CMD:-}" ]; then
    printf '%s %s\n' "${ICODE_TAB_BIN:-icode}" "$*"
    exit 0
fi

exec "${ICODE_TAB_BIN:-icode}" "$@"
