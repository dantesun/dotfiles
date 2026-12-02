# iCode（Textual 应用）的输入法兼容开关。
#
# 背景：Textual 默认会请求 Kitty 键盘协议（发出 ESC[>25u
#   = 1 消歧义 | 8 上报所有按键 | 16 上报关联文本），
# 这样它能区分 Ctrl+i 与 Tab、Ctrl+Shift+X 与 Ctrl+X。
# 代价：中文输入法「中文标点」把 ASCII 键替换成全角字符（；，、）时，
# 终端交付的是「按键标识」而没有关联文本，Textual 只认文本 → 标点丢失。
# 实测：裸 UTF-8 / 带 text 字段的 CSI-u 都能插入；不带 text 的 CSI-u 一律丢失。
#
# 关掉协议的请求，标点就回到普通 UTF-8 路径；影响范围仅限 Textual 应用
# （vim / Neovim 等仍可用 WezTerm 的 kitty 键盘协议）。
export TEXTUAL_DISABLE_KITTY_KEY=1
