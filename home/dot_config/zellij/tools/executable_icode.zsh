# 手敲的 icode 也走 Tab 命名包装：由 ~/.config/oh-my-zsh/0_globals.zsh source 本文件。
# 函数只做转发，改名与跟随逻辑都在 tools/icode-tab.sh 里（那里 exec 真正的 icode，
# 所以不会和这个同名函数递归）。
icode() {
    ~/.config/zellij/tools/icode-tab.sh "$@"
}
