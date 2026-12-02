#!/usr/bin/env bash
# agent 工作区的公共逻辑：被 ~/.local/bin/aw（Alt+a 选项目）与
# tools/icode-tab.sh（Alt+i / 手敲 icode）共同 source。
#
# 放在这里的原因：这两条路都要回答同样三个问题——
#   1. 这个目录该恢复哪条会话？（tools/icode-latest-session.py 负责匹配）
#   2. 新 Tab 叫什么？（末级名 / 显式名，重名时加 -2）
#   3. 项目名怎么解析成目录？（aw 的目录过滤）
# 以前两份代码各写一遍，改一处漏一处。
set -u

_AW_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
. "$_AW_DIR/icode-tab-lib.sh"

# 恢复参数：打印 `-s <12 位短 ID>`，没有命中就什么都不打印。
# 调用方用 `set -- $(aw_resume_args "$dir")` 或直接拼进命令行。
# 开关：ICODE_TAB_RESUME=0 彻底关掉（`aw --new` 也走这个）。
aw_resume_args() {
    local dir=${1:-$PWD} id
    [ "${ICODE_TAB_RESUME:-1}" = "0" ] && return 0
    command -v python3 >/dev/null 2>&1 || return 0
    id=$(python3 "$_AW_DIR/icode-latest-session.py" --cwd "$dir" 2>/dev/null) || return 0
    [ -n "$id" ] && printf -- '-s %s' "$id"
    return 0
}

# 同名的 Tab 已存在时依次加 -2、-3。用 query-tab-names 精确计数，
# 因为布局里的 tab name 会覆盖 new-tab -n（zellij 0.46 实测），改名必须事后做。
aw_unique_tab_name() {
    local base=$1 n
    n=$(zellij action query-tab-names 2>/dev/null | grep -cxF -- "$base" || true)
    if [ "${n:-0}" -eq 0 ]; then
        printf '%s' "$base"
    else
        printf '%s-%s' "$base" "$((n + 1))"
    fi
}

# 列出候选项目目录：先给 ROOT 的直接子目录（老行为），
# 再按 --depth 逐层向下（跳过隐藏目录、node_modules、构建产物）。
aw_list_projects() {
    local root=$1 depth=${2:-3}
    [ -d "$root" ] || return 0
    find "$root" -mindepth 1 -maxdepth "$depth" -type d \
        \( -name '.*' -o -name node_modules -o -name .git -o -name target \
        -o -name dist -o -name build -o -name .worktrees \) -prune -o \
        -type d -print 2>/dev/null | LC_ALL=C sort
}

# 把用户输入解析成目录，打印绝对路径；失败时打印原因并返回 1。
#   1) ROOT/<输入> 存在 → 直接用它（老行为，且最可预测）
#   2) 否则在 ROOT 下按目录名匹配：先完全相同，再包含（忽略大小写）
#   3) 命中多个 → 列出候选让用户选（需要 TTY）
aw_resolve_project() {
    local root=$1 want=${2:-} depth=${3:-3}
    local direct="$root/$want"
    if [ -n "$want" ] && [ -d "$direct" ]; then
        printf '%s\n' "$direct"
        return 0
    fi

    local -a cands=()
    local d base
    if [ -n "$want" ]; then
        # 先找名字完全相同的，找到就不再退到「包含」
        while IFS= read -r d; do
            base=${d##*/}
            [ "$base" = "$want" ] && cands+=("$d")
        done < <(aw_list_projects "$root" "$depth")
        if [ ${#cands[@]} -eq 0 ]; then
            while IFS= read -r d; do
                base=${d##*/}
                case "${base,,}" in
                    *"${want,,}"*) cands+=("$d") ;;
                esac
            done < <(aw_list_projects "$root" "$depth")
        fi
    else
        # 不带参数：只列直接子目录，保持原来「选项目」的心智模型
        while IFS= read -r d; do
            cands+=("$d")
        done < <(aw_list_projects "$root" 1)
    fi

    if [ ${#cands[@]} -eq 0 ]; then
        if [ -n "$want" ]; then
            printf '在 %s 下找不到匹配「%s」的目录（深度 %s）\n' "$root" "$want" "$depth" >&2
        else
            printf '在 %s 下没找到项目目录\n' "$root" >&2
        fi
        return 1
    fi
    if [ ${#cands[@]} -eq 1 ]; then
        printf '%s\n' "${cands[0]}"
        return 0
    fi
    if [ ! -t 0 ]; then
        printf '「%s」匹配到 %d 个目录，非交互环境无法选择：\n' "${want:-项目}" "${#cands[@]}" >&2
        printf '  %s\n' "${cands[@]}" >&2
        return 1
    fi

    printf '匹配到 %d 个目录：\n' "${#cands[@]}"
    local i=1 c
    for c in "${cands[@]}"; do
        printf '  %2d) %s\n' "$i" "${c#"$root"/}"
        i=$((i + 1))
    done
    local pick
    printf '输入序号回车（Ctrl+C 取消）> '
    read -r pick || return 1
    case "$pick" in
        ''|*[!0-9]*) printf '无效选择\n' >&2; return 1 ;;
    esac
    [ "$pick" -ge 1 ] && [ "$pick" -le ${#cands[@]} ] || { printf '无效选择\n' >&2; return 1; }
    printf '%s\n' "${cands[$((pick - 1))]}"
    return 0
}
