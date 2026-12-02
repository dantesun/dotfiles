#!/usr/bin/env bash
# iCode hook：会话开始/恢复后，把所在 zellij Tab 名改成该会话的工作目录（末级名，超长截断）。
#
# 为什么需要它：zellij 0.46 不会采纳「带 name= 的 pane」的 OSC 标题，layouts 里的 pane 都带了名字，
# 所以没法读 iCode 的终端标题来跟随；改用 hook 推送——iCode 的 payload 里有 `cwd`（当前会话工作目录），
# Tab id 由 tools/icode-tab.sh 启动时导出的 ZI_TAB_ID 提供。
#
# 由 ~/.chrys/hooks/hooks.yaml 的 session_start / session_restored 调用，不手工执行。
set -u

[ -n "${ZELLIJ:-}" ] && [ -n "${ZI_TAB_ID:-}" ] || exit 0
payload=${CHRYS_HOOK_PAYLOAD_FILE:-}
[ -r "$payload" ] || exit 0
command -v jq >/dev/null 2>&1 || exit 0

cwd=$(jq -r '.cwd // empty' "$payload" 2>/dev/null)
[ -n "$cwd" ] || exit 0
[ -d "$cwd" ] || exit 0

# 记下「Tab → 会话」映射：通知桥（~/.local/bin/notify-send）据此在 Windows 通知里
# 补上会话 ID 和工作目录。通知桥只继承到 ZI_TAB_ID，拿不到会话 ID。
map_dir=${XDG_CACHE_HOME:-$HOME/.cache}/zellij-icode-tab
session_id=$(jq -r '.session_id // empty' "$payload" 2>/dev/null)
title=$(jq -r '.session_title // .title // empty' "$payload" 2>/dev/null)
mkdir -p "$map_dir" 2>/dev/null && jq -n \
    --arg sid "$session_id" --arg cwd "$cwd" --arg title "$title" \
    --arg at "$(date -Is)" \
    '{session_id: $sid, cwd: $cwd, title: $title, updated_at: $at}' \
    >"$map_dir/$ZI_TAB_ID.json" 2>/dev/null || true

. "$(dirname "${BASH_SOURCE[0]}")/icode-tab-lib.sh"
label=$(icode_tab_label "$cwd")

# 已经是这个名字就不折腾（hook 可能因同一个会话多次触发）
current=$(zellij action list-panes --json 2>/dev/null |
    jq -r --argjson tab "$ZI_TAB_ID" '.[] | select(.tab_id == $tab) | .tab_name' 2>/dev/null |
    head -n 1)
[ "$current" = "$label" ] && exit 0

zellij action rename-tab -t "$ZI_TAB_ID" "$label" >/dev/null 2>&1 || true
