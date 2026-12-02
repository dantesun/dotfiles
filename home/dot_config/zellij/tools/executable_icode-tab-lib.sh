# Tab 名的共用逻辑：被 tools/icode-tab.sh（启动设名）与 tools/icode-tab-hook.sh（会话切换后更新）source。
# 只取末级目录名，超过 ICODE_TAB_MAX 列（默认 18）截成 `…`——宽度在源头控制，
# 否则 iCode 的整条绝对路径会把状态栏挤爆（实测 80 列终端上 mode 和整排 Tab 会被裁掉）。

# 用法: label=$(icode_tab_label "/path/to/project") → "project"
icode_tab_label() {
    local max=${ICODE_TAB_MAX:-18} path=${1%/} base
    base=${path##*/}
    [ -n "$base" ] || base=$path
    if [ "${#base}" -gt "$max" ]; then
        printf '%s…' "${base:0:$((max - 1))}"
    else
        printf '%s' "$base"
    fi
}
