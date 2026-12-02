# zoxide:z 的目录跳转与 Tab 补全。
# 位置:$ZSH_CUSTOM/*.zsh 由 oh-my-zsh.sh 自动 source(在 compinit 之后、.zshrc 余下内容之前),
#       因此这里可以安全使用 compdef。
# 2026-12:从 oh-my-zsh 的 z 插件(zsh-z)迁到 zoxide,数据经
#          `zoxide import --from z --merge ~/.z` 导入;原插件已从 plugins 移除。

if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init zsh)"

  # zoxide 自带的 z 补全只在 `z <空格><Tab>` 时补【本地目录】,
  # 在 `z 词 <空格><Tab>` 时改调 fzf 交互;而原 zsh-z 的 _z 是直接从数据库列候选。
  # 候选来自 `zoxide query -l`(已按 frecency 排序);-V 保持这个顺序,
  # -M 允许大小写不敏感的子串匹配,这样在菜单里继续输入还能缩小到最佳目录。
  _zoxide_dirs() {
    local word=${words[CURRENT]}
    local -a cands
    if [[ -n ${word} && ${word} != -* ]]; then
      cands=("${(@f)$(command zoxide query -l -- "${word}" 2>/dev/null)}")
    else
      cands=("${(@f)$(command zoxide query -l 2>/dev/null)}")
    fi
    (( ${#cands} )) || return 1
    compadd -V zoxide -M 'm:{a-z}={A-Z} l:|=* r:|=*' -a cands
  }

  compdef _zoxide_dirs z
fi
