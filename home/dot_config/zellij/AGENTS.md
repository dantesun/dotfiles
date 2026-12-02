# AGENTS.md —— ~/.config/zellij 的配置原则

这份目录是一台机器上唯一的 zellij 配置（home 配置文件，不是可部署项目）。
改配置前先读完本文件：里面记的是「为什么这么写」和「改哪里会连带坏掉」，
不是 zellij 官方文档的复述。

zellij 0.46.1（`~/.local/bin/zellij` 是官方 release 二进制，直接覆盖安装；
旧版留在 `backups/zellij-bin-0.46.0-*/`）。约束要么本机实测过，要么来自 zjstatus
上游 wiki，后者会标注来源。

---

## 1. 文件地图

| 文件 | 作用 |
| --- | --- |
| `config.kdl` | 主配置。只写偏离默认值的选项，键位继承 `default` 预设。 |
| `layouts/zsh.kdl` | 默认布局（`default_layout "zsh"`）：一个 Tab = 一个裸 shell。 |
| `layouts/icode.kdl` | Alt+i 用的工作区布局：一个 Tab = 一个 icode 实例。 |
| `layouts/remote.kdl` | Alt+r 用的远程布局：左 70% ssh，右侧留一个本地 shell。 |
| `layouts/_zjstatus_block.kdl.txt` | `default_tab_template` 的唯一真源（**不能被 include**，只能人工同步）。 |
| `layouts/zsh_compact.kdl` | 回退版：原生 `compact-bar`，Tab 数量无上限。 |
| `layouts/zsh_native.kdl` | 回退版：原生 `tab-bar` + `status-bar`。 |
| `plugins/*.wasm` | autolock / zjstatus / room / zellij_forgot，全部用 `location="file:..."` 加载。 |
| `tools/inspect-bar.py` | 无头抓状态栏：起一次性 tmux + 临时 zellij 会话，把 bar 首行按字符/底色/字色打出来。 |
| `tools/icode-tab.sh` | iCode 启动包装：先把 Tab 名改成 `ICODE_TAB_NAME`（没给就用工作目录末级名，超长截断），导出 `ZI_TAB_ID`；裸启动时自动补 `-s` 恢复「最长匹配」的那条会话，再 exec icode。 |
| `tools/icode-latest-session.py` | 按最长匹配找会话：目录完全一致优先，其次最近的祖先目录（跳过 `~`、`/tmp` 这类宽目录），打印 12 位短 ID。 |
| `tools/agent-workspace-lib.sh` | `aw` 与 `icode-tab.sh` 共用的逻辑：恢复参数、Tab 唯一名、项目目录过滤。改一处两边都生效。 |
| `~/.local/bin/aw`（**不在本目录**） | Alt+a 的选项目入口：`aw` 选直接子目录、`aw <名字>` 按目录名过滤（可命中子目录，如 `website` → `picket-code/website`）、`aw --here`、`aw --new`。它 source 上面的 lib，备份在 `backups/agent-launcher-*/`。 |
| `tools/icode-tab-hook.sh` | iCode hook 侧：按会话 payload 的 `cwd` 更新同一个 Tab 的名字，并把 `{session_id, cwd}` 写进 `~/.cache/zellij-icode-tab/<tab>.json`（供通知桥补上下文）。 |
| `tools/icode-tab-lib.sh` | 上面两个脚本共用的取名逻辑（末级名 + 超长截断）。 |
| `tools/icode.zsh` | 给交互式 zsh 用的 `icode()` 包装，让手敲的 `icode` 也走 `tools/icode-tab.sh`。 |
| `backups/` | 改动前的快照，按 `<主题>-<时间戳>/` 存放。改动前先复制一份进去。 |

装配关系：`config.kdl` 定 theme / default_layout / 键位；每个 layout 自带
`default_tab_template` 决定这一版 Tab 的外观与 bar；`.wasm` 由 plugin 块按需加载。
**没有 include 机制**，所以三个 layout 里的 zjstatus 块是同一段文字的副本。

---

## 2. 硬约束（踩过坑的）

1. **KDL 必须多行写。** 这版解析器不接受 `pane name="X" }` 这类单行紧凑写法。
2. **bar 在 `default_tab_template` 里的位置决定上下**：写在 `children` 之前 = 顶部（现状），
   写在之后 = 底部。挪位置时只挪这一个 pane，别动 `children`。
3. **zjstatus 每个 Tab 一个 wasm 实例，实例上限≈可用线程数（本机 22）。**
   第 22 个 Tab 起状态栏会停在 `Loading ...`，表现像「所有 Tab 都没了」。
   Tab 可能超过 20 个的场景走 `zsh_compact` / `zsh_native`（原生插件不占池子，实测 61 个正常）。
4. **`Ctrl+g` 必须 `unbind`**：0.46 的 `default` 预设把它绑成「切到 Locked」，
   不 unbind 就会吃掉本该透传给 iCode 的侧边栏开关。锁定改绑 `Alt+g`。
5. **覆盖预设键位时直接在 `shared_except` / `shared_among` 里写同键 bind**（用户 bind 会顶掉预设），
   不要写成「先 unbind 再 bind」——实测 unbind 之后再 bind 会丢绑定。
   `Alt+i` 这类要跨模式一致的键放 `shared_except "locked"`，`Alt+数字` 放 `shared_among "normal" "locked"`。
6. **`border_enabled "true"` 要求 bar 的 `pane` 高度为 2**（zjstatus wiki 明确要求，本机未试）；
   现在 bar 是 `size=1` + 无边框，别只改一项。
7. **zellij 里再开 zellij（ssh 到远端再 attach）**：`nested_session_handling "never"`，
   否则聚焦那个 pane 会弹「Zoom in and control」把整个 Tab 顶掉。
8. **剪贴板**：zellij 不透传 pane 里的 OSC52，必须靠 `copy_command "xclip -selection clipboard"`。
9. 改完必须 `zellij setup --check`，输出要有 `[CONFIG FILE]: Well defined.`；
   layout 报错时错误会挂在 `config.kdl` 里引用该 layout 的那一行，别被行号骗了。
10. **改名 Tab 没有默认直接热键**：0.46 的 `default` 预设是 `Alt+t` 进 Tab 模式再按 `r`，
    而 Tab 模式在 Locked 下进不去（autolock 常驻锁定时就等于没有）。`config.kdl` 已在
    `shared_among "normal" "locked"` 里绑了 `Alt+~`（`SwitchToMode "RenameTab"` + `TabNameInput 0`），
    两种状态都能按。副作用：改名提交后模式回到 Normal，所以从 Locked 改名会被顺带解锁。
11. **回到上一个 Tab = `Alt+b`**（`ToggleTab`，等价 tmux 的 `prefix + l`）。这个动作预设只绑在
    Tab 模式里（`Alt+t` 后按 `Tab`），Locked 下进不去，所以在 `shared_among "normal" "locked"`
    里搬到了 `Alt+b`。它按「上一个活动 Tab」记忆，与编号顺序无关，连按两次即来回切。
12. **鼠标拖动重排 Tab 只有原生 `tab-bar` / `compact-bar` 支持**（zellij 0.46.0 起，
    上游 PR #5697）。zjstatus 是插件自绘的一行文本，只实现了「点一下切过去」
    （`src/widgets/tabs.rs:181` 的 `process_click` → `switch_tab_to`），没有拖动逻辑，
    所以用 zjstatus 的布局里拖不动 Tab。要拖动就换 `zsh_compact.kdl` / `zsh_native.kdl`。
    键盘排序：`Alt+Shift+h` 左移、`Alt+Shift+l` 右移（`shared_among "normal" "locked"`，锁定时也可用）。
    为什么不用 Alt+i / Alt+o：`Alt+i` 被 iCode 占用；预设只带 `Alt+o` 右移、没有配对左移，
    单个键容易让人以为左移坏了，所以 `config.kdl` 里 `unbind "Alt o"` 整对换掉。
    `Alt+h` / `Alt+l` 本身是「焦点往左/右走」，加 Shift 挪 Tab，手势分层不另记字母。
13. **不要把 `Alt+Shift+h/l` 和 `Alt+Shift+←/→` 混用**：三者实测都能触发（zellij 认 `ESC h`
    这类大写字母也认 `ESC[1;4D`），但箭头组合在 Windows 侧常被宿主抢走做选区，别依赖。
14. **布局里带 `command` 的 pane 必须写 `close_on_exit=true`**。动态创建的 Tab（`Alt+i` 的
    `NewTab` + layout、`zellij action new-tab --layout`）里，command pane 的进程结束后 zellij
    会把 pane 留成 `exited` 状态（hold），tab 不关闭；它若是最后一个 Tab，session 就结束不了，
    客户端停在一个不接受输入的空白屏上，只能 Ctrl+C 才能退出（实测：`list-panes --json` 里
    `exited:true`、`pane_command:null`）。静态布局在会话启动时不复现，所以这个问题只在
    `Alt+i` 这条路上出现。`layouts/icode.kdl` 的 pane 已加。

---

## 3. 状态栏（zjstatus）设计规范

### 3.1 位置与尺寸

- **两行**（`pane size=2 borderless=true`），在 `default_tab_template` 里写在 `children` **之前**，
  所以 bar 在**顶部**（离 Tab 最近，代价是可能和 Neovim 的 statusline 混成一条）。
  想放到最下面就把这个 pane 挪到 `children` 之后。
  第二行是**刻意的留白**：zjstatus 只画第一行，多出来的那一行是空白（终端底色），
  用来和下面的内容分开——因为单 pane 的 Tab 不画边框，`size=1` 时 bar 会直接贴住内容（实测抓屏）。
- 结构：`format_left "{mode}{tabs}"` / `format_center ""` / `format_right "{attention}{datetime}"`。
  实际内容靠左：模式块 + Tab 签都在左边，右边只有状态灯合计和时钟。
- 溢出策略：`format_hide_on_overlength "true"` + `format_precedence "lcr"`（先丢右边），
  Tab 窗口 `tab_display_count "9"`；被折叠的两端各折成一枚 `<+N` / `+N>` 暗签。

### 3.2 形状语法

单行终端做不出真正的圆角矩形，靠 Powerline 的两个半圆形字形拼出「一端方、一端圆」的签：

| 码点 | 上游字形名 | 实测朝向 | 用在哪 |
| --- | --- | --- | --- |
| `U+E0B4` | `right-half-circle-thick` | 左边缘平直、向右鼓出 | mode 的**右圆角**收口；tab 胶囊的**右端** |
| `U+E0B6` | `left-half-circle-thick` | 右边缘平直、向左鼓出 | tab 胶囊的**左端** |

> 朝向不是抄名字来的：把两个字形栅格化看过形状、又比对了上游
> `powerline-extra-symbols/src/uniE0B4_right-half-circle-thick.eps` 的命名。
> Nerd Fonts 的目录里「left/right」与 Web 上常见的叫法相反，**别凭名字对调码点**——
> 对调后圆角会朝里、接缝处出现缺口。

- **mode = 左方右圆**（标签）：`#[bg=$色,fg=$bg,bold] LABEL #[bg=$bg,fg=$色]U+E0B4 `
  —— 色块从左边屏幕沿长出，右端收一个圆角。
- **tab = 胶囊**（两端圆角）：`#[bg=$bg,fg=$色]U+E0B6#[bg=$色,fg=$字色] INDEX_NAME #[bg=$bg,fg=$色]U+E0B4 `
  —— 两端各一枚半圆形，中间是平直的身子；右端收口必须写在 body 之后、空隙之前。

两种形状是刻意的对比：mode 只有右端圆（从屏幕左沿长出来的标签），tab 两端都圆（独立的胶囊），
所以「当前模式」和「有哪些 Tab」不会混成同一种东西。

排版规律：每个元素都以一格非文字格开头（mode 用空格，tab 用圆弧），所以左边距天然对齐；
元素之间固定留一格 bar 底色，**不用 `tab_separator`**（留空串）。

### 3.3 颜色角色（Catppuccin Mocha）

所有颜色先写成 `color_*` 别名，形状代码只引用 `$别名`——换配色只改那一段。

| 别名 | 值 | 角色 |
| --- | --- | --- |
| `bg` | `#1e1e2e` base | Tab 胶囊的孔、彩底上的字（黄底深字） |
| `bar` | `#313244` surface0 | bar 底色：整条 Tab 行是一条色带，靠它和终端背景（同为 `#1e1e2e`）分开 |
| `surface` | `#313244` surface0 | 备用；换成 `$bar` 之后已无引用 |
| `subtext` | `#a6adc8` subtext0 | 非活动 Tab 编号、时钟 |
| `dim` | `#6c7086` overlay0 | 溢出截断签 `<+N` / `+N>` |
| `green` | `#a6e3a1` | NORMAL（可操作） |
| `red` | `#f38ba8` | LOCKED（被锁） |
| `yellow` | `#f9e2af` | 结构变更（RESIZE / RENAME-TAB）+ **活动 Tab** |
| `blue` | `#89b4fa` | 容器（PANE / SESSION / PROMPT） |
| `magenta` | `#cba6f7` | 导航（TAB / MOVE / TMUX） |
| `orange` | `#fab387` | SCROLL（看历史） |
| `cyan` | `#94e2d5` | 搜索（SEARCH / RENAME-PANE） |

规则：**整条 bar 只允许一个重彩块**。现在那个块是活动 Tab（黄底深字）；
其余 Tab 压到 surface0，只靠编号和胶囊轮廓维持存在感。

### 3.4 信息策略

- 活动 Tab 显示 `编号 名字`，非活动 Tab **只显示编号**——省宽度，找 Tab 用 `Alt+s`（room 模糊搜索）。
  想改成全显名字：把 `tab_normal*` 里的 `{index}` 换成 `{index} {name}`。
- 全屏 / 同步 / 浮动 三种状态各有独立格式，指示符接在编号后面。
- 宽度预算：一枚非活动胶囊 = 左角 1 + ` 编号 ` 3 + 右角 1 + 空隙 1 = 6 格；
  9 枚窗口 ≈ 54 格，加 mode 10 格、活动胶囊 ≥10 格，窄终端会触发 `format_hide_on_overlength`
  把右端的时钟先丢掉。要腾宽度就砍 `tab_display_count`，别去掉圆角。
  有状态时活动胶囊多 1 格（图标），没状态时宽度不变。
- **状态灯（`{attention}`）画在胶囊内、紧贴右端圆角**：`… {name} {attention}` 之后才是 `U+E0B4`。
  图标自己不写颜色，继承所在位置的样式——活动 Tab 上是黄底深字（`$bg`，对比约 13:1），
  非活动 Tab 与右侧合计用 `$fg`。代价是四种状态不再靠颜色区分，只认字形（铃 / 转圈 / 勾 / 叉）；
  想在黄底上保留颜色只能给图标加底色块，那会在胶囊里挖出一个深色缺口，所以不做。
  右侧合计的「图标 数字」间距由 `attention_count_format "{icon} {count}"` 给，
  `attention_*` 里不要再留尾随空格（会变成胶囊里的一个空色格）。
- 右端只放两样：状态灯合计 `{counts}` 和时钟（`%m-%d %H:%M`，`Asia/Shanghai`）。

### 3.5 修改后的验证

```bash
cd ~/.config/zellij
zellij setup --check | grep CONFIG                       # 必须 Well defined.
for f in layouts/zsh.kdl layouts/icode.kdl layouts/remote.kdl; do
  awk '/^    default_tab_template \{/{p=1} p{print} /^    \}/{if(p)exit}' "$f" | md5sum
done                                                     # 三行必须一模一样
python3 tools/inspect-bar.py --tabs 4                    # 看形状/配色是否按预期落盘
python3 tools/inspect-bar.py --tabs 4 --attention working  # 看状态灯是否落在活动胶囊内
python3 tools/inspect-bar.py --tabs 11                   # 看 <+N / +N> 截断签
python3 tools/inspect-bar.py --layout zsh_compact.kdl --line -1   # 原生 bar 在底部
```

`inspect-bar.py` 输出三行：`txt` 是字符，`bg`/`fg` 是每格的底色/字色代号
（`B`=base `S`=surface `Y`=黄 …），肉眼就能核对「圆角在哪、间隙是否等宽」。
它用独立 tmux socket（`-L zjbar-check`）和独立 zellij 会话名，不会碰正在用的会话。
`--attention STATE` 通过 `zellij pipe zjstatus::agent::<state>::tab<N>` 给第 N 个 Tab
（默认当前活动 Tab）上报状态，可选 `working` / `done` / `failed` / `needs_you` / `idle`。

---

## 4. 三处副本的同步规则

`layouts/_zjstatus_block.kdl.txt` 是给人和 agent 读的真源；
`zsh.kdl` / `icode.kdl` / `remote.kdl` 各自内嵌一份**逐字相同**的副本（zellij 不支持 include）。
改样式时三处一起改，改完跑 3.5 的 md5 校验。历史备份在 `backups/`。

---

## 5. 已知问题 / 待办

1. 样式改动只作用于**新建的 Tab**。已打开的 Tab 用的是旧格式，必须重开会话才能看到。
2. `command_git_branch` 已配置但 `format_*` 里没有 `{command_git_branch}`，**当前不显示**。
   想显示：`format_right "{command_git_branch}{attention}{datetime}"`。
3. `tab_rename` 未配置，重命名 Tab 时沿用默认（活动 Tab）样式。
4. 装了 autolock，**LOCKED 才是常驻状态**，红色块会一直亮着。嫌吵就把 `mode_locked`
   换成 `$surface` 底 + `$magenta` 字；换之前确认自己还分得清有没有锁。
5. Nerd 图标（同步/全屏/浮动的指示符、attention 灯）看起来没居中，**不是配置问题，是字体问题**：
   图标走了 fallback 字体（例如主字体不带图标，再挂一个 `Nerd Font Symbols`）时，
   那一格的 advance 按另一套字体度量算，后面的字符就被推移。
   本机 WezTerm 用单一 Nerd 补丁字体（`Maple Mono NF CN`），给图标再挂第二个字体就会歪。
   自查：`fc-match "Maple Mono NF CN"` 是否命中同一个文件、图标是否占 1 格。
6. `pane_frames true` 是刻意的（要 pane 边框）；zjstatus wiki 建议关掉，
   关掉后 zjstatus 会自己接管边框，行为不同——改之前先想清楚要哪种。
   注意：**只有一个 pane 的 Tab 不画边框**（实测抓屏里 bar 下一行就是内容）。
   所以 bar 的 pane 用了 `size=2`：第一行画 bar，第二行是留白，把 Tab 行和内容分开。
   别把它改回 `size=1`——那样又贴住了。也不要改用 `border_enabled "true"` + `borderless=false`：
   实测那个组合把边框线画在 bar **上方**（`─` 在 mode 块之上），bar 和内容仍然贴着。
7. Tab 名 = iCode 当前工作目录的末级名（默认最多 18 列，超长截成 `…`）。三条路都进
   `tools/icode-tab.sh`：`Alt+i` 布局、`aw`、以及 `tools/icode.zsh` 里的 `icode()` 包装
   （在 `~/.config/oh-my-zsh/0_globals.zsh` 里 source）。
   - **不要**改成 zjstatus 的 `{focused_pane_title}`：iCode 写进 OSC 标题的是整条绝对路径，
     实测 80 列终端上 `format_hide_on_overlength` 会把 mode 和整排 Tab 一起裁掉，只剩路径尾巴。
   - **也不要**指望读 pane 标题来跟随：zellij 0.46 对带 `name=` 的 pane（layouts 里的 pane 都带）
     **不采纳 OSC 标题**，实测标题恒为 name 值；去掉 name 后 OSC 才生效，但帧标题会变成整条路径。
   - 会话切目录靠 hook 推送：`tools/icode-tab-hook.sh` 读 iCode payload 的 `cwd`，
     用启动时导出的 `ZI_TAB_ID` 改名。已挂在 `~/.chrys/hooks/hooks.yaml` 的
     `session_start` / `session_restored`（不在本目录，动它之前先备份）。
     没有 `ZI_TAB_ID` 的会话（例如绕开包装直接跑 icode）会被脚本跳过。
   - 手动 `Alt+~` 改过的名字，会在下次会话事件时被覆盖回目录名。
   - 同一个 hook 还会写 `~/.cache/zellij-icode-tab/<ZI_TAB_ID>.json`（会话 ID + cwd）。
     `~/.local/bin/notify-send` 这个 WSL→Windows 通知桥读它，在通知正文里补上
     「会话 xxxxxxxx · 工作目录」；点通知用 AppActivate 把 WezTerm 提到前台。
     注意 iCode 只等 3 秒（`app/tui/notifications/drivers.py` 的 `_COMMAND_TIMEOUT_SECONDS`），
     所以桥必须先 `Start-Process` 脱离出弹窗进程再秒回，否则通知会被杀。
   - **裸启动自动恢复会话，按最长匹配**：`tools/icode-tab.sh` 只在不带任何参数时
     调 `tools/icode-latest-session.py`，把 `-s <12 位短 ID>` 补上。规则：
     只认 `kind == "chat"`；`realpath(primary_cwd)` 与 `$PWD` **完全一致**优先，
     否则取最近的**祖先目录**（`$PWD` 以 `host + "/"` 开头）。
     多个候选取「host 路径最长」的，同 host 按 `updated_at` 取最新。
     `ICODE_TAB_RESUME=0` 可关掉；带了任何参数（`-s` / `-m` / `-C` / `--workspace` / 子命令）
     一律不插手。
     - 例：`picket-code/website` 与 `picket-code` 都有会话时，在 `website` 启动命中 website，
       在 `website/styles` 也命中 website，在 `picket-code` 命中 picket-code。
     - **只向上、不向下**：在 `~/workspace` 启动不会去猜 `git-ai`。
     - `~`、`/`、`/tmp`、`/home` 上的会话**只允许精确命中**，不给子目录兜底
       （否则从 `/tmp/x` 启动会跳到 `/tmp` 的会话）。用 `ICODE_RESUME_NO_ANCESTOR`（冒号分隔）覆盖。
     - **不拦截占用**：目标会话已被别的窗口打开时照样传 `-s`，由 iCode 弹「接管」对话框。
   - 同一个目录要**另开**一条独立会话（目录已被最长匹配占住时）：`aw --new`，
     它是 `ICODE_TAB_RESUME=0` 的快捷方式。
   - 匹配靠**读每个 `session.json` 的头 8 KB**（文件是 `{"meta": …}` 开头，
       `session_id/updated_at/kind/primary_cwd` 都在前 1 KB），全量 149 个约 0.09s；
       全量 `json.load` 要 3.9s（有 67 MB 的会话），别那么写。
     - **不要改用 `sessions/.cache/session_catalog.json`**：它省事但会滞后
       （实测 catalog 写于 22:29，会话 22:44 还在更新），拿它排序会把刚聊过的排在后面。

---

## 6. 改动边界

- 只改被要求的那一块；顺手改别人的键位/主题/回退布局属于越界。
- 不动 `plugins/*.wasm`（二进制，删了只能重下）。
- 不提交、不推远端：这个目录不是 git 仓库。
- 改动前先 `cp` 到 `backups/<主题>-<时间戳>/`，包含 `config.kdl` 与被改的 layout。
