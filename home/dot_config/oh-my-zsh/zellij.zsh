# zellij 的快捷入口。
# 位置：$ZSH_CUSTOM/*.zsh —— 你的 ZSH_CUSTOM=$HOME/.config/oh-my-zsh，
#       oh-my-zsh.sh 会逐个 source 这个目录下的 *.zsh（在 plugins 之后）。
# 背景：WezTerm 的 default_prog 现在只是一个普通 zsh，不再自动进 zellij；
#       需要多 Tab / Alt+a / Alt+r 时手工进会话即可。
# 依赖：$ZSH_CUSTOM/0_globals.zsh 里的 has_cmd()（按文件名顺序先于本文件加载）。

if has_cmd zellij; then

  # 进固定会话 main：没有则新建，有则接上，已退出(EXITED)则复活
  # （复活靠 config.kdl 里的 session_serialization）
  alias zj='zellij attach --create main'

  # 会话一览（EXITED 的也在，可直接 attach 复活）
  alias zjl='zellij list-sessions'

  # 会话名（只列名字，方便脚本/复制）
  alias zjls='zellij list-sessions --short'

  # 清掉所有已退出(EXITED)的会话记录。zellij 不会自动回收，久了列表会很长。
  # 用 delete-session 而不是 kill-session：对 EXITED 会话 kill 是空操作。
  function zjc() {
    local s
    zellij list-sessions 2>/dev/null | awk '/EXITED/ {print $1}' | while read -r s; do
      print -r -- "删除已退出会话: $s"
      zellij delete-session "$s" >/dev/null 2>&1
    done
  }

fi
