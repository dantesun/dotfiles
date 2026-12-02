# chezmoi + mise 迁移调研（yadm + asdf → chezmoi + mise）

调研日期 2026-12-02。版本基线：chezmoi **v2.74.2**、mise **v2026.12.0**（据官方站点侧栏）、asdf **0.20.2**（本机）、yadm **3.2.2**（本机）。本机未安装 chezmoi / mise，chezmoi 与 mise 的行为均来自其官方文档与 v2.74.2 源码，**非本机实测**；本机事实（路径、版本、体积、文件内容）均为实测。

范围：替换版本管理器（asdf → mise）与 dotfiles 管理器（yadm → chezmoi），并把 zellij、nvim、wezterm（Windows 侧）纳入管理，同时移除已废弃的 tmux。

## 结论

1. **两件事可以分开做，先 mise 后 chezmoi。** mise 只碰版本与 PATH，chezmoi 会重写 `$HOME` 下每一个受管文件的路径与权限；把 mise 放在前面，出问题时变量更少。
2. **不要试图让 chezmoi 直接读现有 yadm 仓库。** chezmoi 的源状态靠文件名编码（`dot_zshrc`、`private_dot_ssh/…`），而它会**静默跳过**源目录里所有以 `.` 开头的条目（[design FAQ](https://www.chezmoi.io/user-guide/frequently-asked-questions/design/)）。指向该仓库的结果是 `chezmoi managed` 为空、且无任何报错。源目录用默认 `~/.local/share/chezmoi`，remote 继续用 `https://github.com/dantesun/dotfiles.git`。
3. **迁移的成本在「重命名 150 个文件」和「收口两处漂移」，不在工具本身。** 用 `chezmoi add <目标路径>` 让它自己生成前缀；手工 `mv` 必丢权限位（本机 yadm 索引里 9 个文件是 `100755`，其中 `.ideavimrc` 这种反直觉项）。
4. **先 `chezmoi init` 再 `chezmoi -n -v apply`，不要 `init --apply`。** 对「chezmoi 从未写过的目标文件」默认是**静默覆盖**，只有 `--interactive` / `--less-interactive` 才会问（[apply](https://www.chezmoi.io/reference/commands/apply/)）。
5. **`chezmoi apply` 不会删除目标文件。** 源里删掉的条目不再被遍历；删文件走 `destroy`（连源一起删）、`forget`（只放源）、`.chezmoiremove` 或 `remove_` 属性（[destroy](https://www.chezmoi.io/reference/commands/destroy/)、[.chezmoiremove](https://www.chezmoi.io/reference/special-files/chezmoiremove/)）。所以 tmux 拆除必须显式删磁盘残留。
6. **mise 侧 11 个工具里 10 个走内置 backend，只有 ghostty 必须保留 asdf 插件**（`asdf:ilvez/asdf-ghostty`，registry 无 ghostty 条目）。`java oracle-17.0.12` 不用换发行版：mise-java 目录里 `vendor=oracle` 的 17.0.12 与 asdf-java 取的是**同一个 URL、同一个 sha256**。
7. **`~/.tool-versions` 迁移后必须移走。** mise 会把它当「项目级」配置读取，优先级高于 `~/.config/mise/config.toml`，留着会盖掉新全局配置（[comparison](https://mise.jdx.dev/dev-tools/comparison-to-asdf.html)）。
8. **asdf 有两处 PATH 注入，不止 `.zshrc` 的插件列表。** 另一处在 `~/.config/oh-my-zsh/0_globals.zsh:98`。漏掉这处，旧 shim 仍在 PATH 上；叠加 `not_found_system_fallback` 默认 `true`，解析失败会静默跑同名系统二进制（[settings](https://mise.jdx.dev/configuration/settings.html)）。
9. **nvim 保持独立仓库，不并入 chezmoi。** `~/.config/nvim` 是 CodeHub 上的 `nvim-plugins.git`（341 文件 / 123 提交），用 `.chezmoiignore` 忽略即可；`chezmoi add --recursive` 会把 300+ 个 lazy.nvim 插件文件一起吞进来。
10. **zellij 的 96M `backups/` 与 7.8M `plugins/*.wasm` 都不入库**：备份是本地迭代快照，wasm 用 `.chezmoiexternal` 的 `type="file"` 按 release URL 拉取。

## 三个必须先确认的前提

### P1. yadm 的仓库不在 `~/workspace/dotfiles`

实测 `yadm introspect repo` → `/home/dsun/.local/share/yadm/repo.git`，其 `config` 里 `worktree = /home/dsun`，remote 指向 `https://github.com/dantesun/dotfiles`。`~/workspace/dotfiles` 是同一 remote 的**另一个普通 clone**（自带 `.git`、无 `worktree` 设置）。

**已收口（2026-12-02）**：真源定为 `$HOME`（真正在跑的配置）。实盘三处漂移已提交为 `801c6ba` 并推送，`~/workspace/dotfiles` 已 `git pull --ff-only` 快进到同一提交，三个文件与实盘 `cmp` 逐字节一致。回滚锚点是 tag `pre-chezmoi`（指向 `801c6ba`，已推到 origin）。

当时的三处漂移，留档备查：

| 文件 | 实盘改动 |
|---|---|
| `.zshrc` | 去掉 `z` 插件（zoxide 改由 `$ZSH_CUSTOM/zoxide.zsh` 加载） |
| `.config/oh-my-zsh/0_globals.zsh` | `exa` → `eza`；新增 source `~/.config/zellij/tools/icode.zsh` |
| `.ssh/config` | 删掉 6 个 Host 段（`vps.dsun.me`、`vps1.dsun.me`、`119.13.92.149`、`login1.*.alibaba.org`、`ulanqab-cse`），只剩通配项；旧内容可从 `pre-chezmoi` tag 取回 |

`~/workspace/dotfiles` 现在的定位是**只读镜像**：只 pull 不编辑。它内部的 `AGENTS.md`、`docs/` 通过该 clone 的 `.git/info/exclude` 本地忽略——**不能**提交进 dotfiles 仓库。原因：yadm 把这套配置仓库的 work-tree 直接设为 `$HOME`，仓库内的相对路径就是 `$HOME` 下的相对路径。提交仓库根的 `AGENTS.md`，等于让 yadm 去管理 `~/AGENTS.md`；`~` 下已有同名文件，一旦 apply 两边会互相覆盖。这两份文档在阶段 2 迁移到 chezmoi 源目录（那里的 `docs/` 不是 `dot_*` 条目，chezmoi 不会当目标处理）。

yadm 侧已在 `~/.gitignore`（即 `core.excludesFile`）加入 `workspace/dotfiles/`、`.local/share/chezmoi/`、`.local/share/yadm/`（commit `8a93827`），防止任何一次 `yadm add -A` 把工作副本吸进仓库。

### P2. chezmoi 不认 yadm 的目录命名，且不会提醒

`internal/chezmoi/sourcestate.go`（v2.74.2）对以 `.` 开头的源条目 `SkipDir` / `return nil`；`IsSuspiciousSourceDirEntry` 只对未识别的 `.chezmoi*` 报 suspicious。设计文档口径：「chezmoi ignores all files and directories that start with `.` so no special whitelists are needed for version control systems and their control files」。结论：把 yadm 仓库当源目录 = 空源状态、零错误输出。

### P3. `~/.config` 下有三个对象当前完全没被 yadm 管理

| 对象 | 现状 | 迁移影响 |
|---|---|---|
| `~/.config/zellij` | 104M（`backups/` 96M、`plugins/*.wasm` 7.8M、`tools/` 72K）；含 `config.kdl.bak`、`config.kdl.20261113-115149.bak`、`AGENTS.md` | 需选择性纳入，见下文 D1 |
| `~/.config/nvim` | 独立 git 仓库，remote `ssh://git@codehub-dg-g.huawei.com:2222/<redacted-work-id>/nvim-plugins.git` | 保持独立，见 D2 |
| `~/.config/wezterm/wezterm.lua` | 在 WSL 侧有一份；Windows 侧 `C:\Users\<redacted-work-id>\.config\wezterm\` 不存在（未验证 wezterm 实际加载哪份） | 见 D3 |

## 现状清单（实测）

**yadm 侧**：150 个 tracked 文件。`.zshrc`、`.p10k.zsh`、`.gitconfig`、`.ideavimrc`、`.vimrc` + `.vim/{colors,plugin,syntax,UltiSnips}`、`.dircolors.256dark`、`.ssh/config`、`.config/k9s/*`、`.config/oh-my-zsh/{0_globals.zsh,plugins/proxy/*}`、`.config/starship.toml`、`.config/zsh/secrets.zsh.example`、`.config/yadm/bootstrap` + `bootstrap.d/{asdf,cacerts,docker,nexus,starship,wsl,zsh}/`、`powershell-profile/main/Microsoft.PowerShell_profile.ps1`，以及**已废弃的 tmux**：`.tmux.conf`、`.tmux/pi-status.sh`、vendored `.tmux/plugins/tmux-cpu/**`。

**asdf 侧**：可执行文件 `~/.local/bin/asdf`（0.20.2，Go 版），数据目录 `~/.asdf`（**不是 git 仓库**）。`~/.tool-versions` 11 行；11 个第三方插件（nodejs/java/maven/lazydocker/python/golang/bun/neovim/lua/zig/ghostty）。PATH 注入两处：oh-my-zsh `asdf` 插件 + `~/.config/oh-my-zsh/0_globals.zsh:97-98`。

**与迁移冲突的现存事实**：

- `~/.config/yadm/bootstrap.d/asdf/install.sh` 仍在 clone asdf **v0.13.1** 到 `~/.asdf`，与真实的 0.20.2 安装语义冲突（bootstrap 把数据目录当安装目录）。
- 两个 venv 硬指向 asdf 的 Python：`~/workspace/openjiuwen/jiuwenswarm/.venv/pyvenv.cfg`、`~/workspace/PPTutor/.venv/pyvenv.cfg` 的 `home = /home/dsun/.asdf/installs/python/3.12.8/bin`。
- 项目级 `.tool-versions` 四处：`~/workspace/.tool-versions`（`java zulu-17.56.15`）、`gryph/`（golang 1.25.6 + gitleaks）、`hcs-861-api/`（neovim stable）、`httpbun/`（golang 1.25.1）。`~/workspace/.tool-versions` 的 zulu 会盖住全局 oracle 17，这是现有行为。
- `nvim` 在当前 asdf 下是 `stable` → 实为 `NVIM v0.12.5`（滚动 tag，不是固定版本）。
- p10k **未启用**（`plugins=` 里是 starship，`.zshrc` 无 instant prompt 前置块），所以「instant prompt 与 activate 顺序」是潜在问题而非现存问题。
- `JAVA_HOME` 当前为空（`0_globals.zsh` 只在 cygwin 分支设置）。

## 迁移路线

### 阶段 0：收口（已完成 2026-12-02）

```bash
cd ~
yadm add -u && yadm commit -m "checkpoint: adopt live state before chezmoi migration"
yadm tag -a pre-chezmoi -m "last yadm state before migrating to chezmoi + mise"
yadm push origin master --follow-tags
git -C ~/workspace/dotfiles pull --ff-only   # 镜像快进，避免两个工作副本
```

验证结果：`yadm status` 干净；tag `pre-chezmoi` 在本地与 origin 均存在；镜像 clone 的 `.zshrc`、`.ssh/config`、`.config/oh-my-zsh/0_globals.zsh` 与实盘 `cmp` 一致。

### 阶段 1：mise（已完成 2026-12-02）

结果：mise **2026.11.16** 装在 `~/.local/bin`，11 个工具全部由 mise 提供；asdf 的两处注入已摘除，`~/.tool-versions` 改名 `~/.tool-versions.pre-mise`；`mise doctor` → **No problems found**；新 shell 启动 **0.10–0.11 s**。

```bash
curl -fsSL https://mise.run | sh
mise use -p ~/.config/mise/config.toml node@26.5.0 go@1.26.3 python@3.12.8 \
  java@oracle-17.0.12 maven@3.9.9 zig@0.17.0 bun@1.3.14 lua@5.5.1 \
  lazydocker@0.25.2 neovim@0.12.5
mise plugins install ghostty https://github.com/ilvez/asdf-ghostty
mv ~/.tool-versions ~/.tool-versions.pre-mise
# .zshrc 去 asdf 插件、末尾加 eval "$(mise activate zsh)"
# 0_globals.zsh 删掉 ~/.asdf/shims 的 PATH 注入
```

与原计划的六处偏差（都是实测撞出来的）：

| 项 | 原计划 | 实际 |
|---|---|---|
| 写全局配置 | `mise use -g ...` | `mise use -p ~/.config/mise/config.toml`。`use` 没有 `--no-install`，会边写边装；`-p` 显式指定目标，避免写进 `~/.tool-versions` |
| neovim | 假设有 `stable` | 确认**没有**（远端最高 0.12.6，asdf 的 `stable` 当时是 0.12.5）→ 钉 `0.12.5` |
| python | 直接装 | 失败：`No GitHub artifact attestations found` → `mise settings python.github_attestations=false`（写进 config.toml 并注明原因） |
| ghostty 插件 | `mise plugins install asdf:ilvez/asdf-ghostty` | 该写法把 `asdf:` 当主机名；正确形式 `mise plugins install ghostty <git-url>` |
| ghostty 构建 | 插件自动构建 | 连败两次：① 插件用 `mise exec` 传 `-Doptimize=...`，新版 mise 要求 `--`，用真实 zig 的 PATH 可绕过；② ghostty 1.3.1 要求 **zig v0.15.2**，环境是 0.17.0。改用 asdf 已构建好的目录迁入 `installs/ghostty/1.3.1` |
| activate 位置 | oh-my-zsh 之后 | 必须放 `.zshrc` **最末**：`~/.opencode/bin` 在其后前插会让 mise 工具路径不再最先，`mise doctor` 报 warning |

网络：直连 15–28 kB/s（java 182 MB 需 2.5 h）；`HTTPS_PROXY=http://127.0.0.1:7890`（mihomo）后 **26 MB/s**。

项目级版本文件（mise 会读 `.tool-versions`，缺版本就回落，因此一并补齐）：

| 路径 | 内容 | 处理 |
|---|---|---|
| `~/workspace/.tool-versions` | `java zulu-17.56.15` | 解析为 `zulu-17.56.15.0`，已装 |
| `~/workspace/gryph/.tool-versions` | `golang 1.25.6`、`gitleaks 8.30.0` | 已装 |
| `~/workspace/httpbun/.tool-versions` | `golang 1.25.1` | 已装 |
| `~/workspace/hcs-861-api/.tool-versions` | `neovim stable` | mise 整行忽略 → 改为 `neovim 0.12.5` |

验证（实测）：干净 PATH 下 `zsh -ic` 里 `command -v` 的 11 个工具全部指向 `~/.local/share/mise/installs/...`，PATH 中无 asdf；5 个目录（`~`、`~/workspace`、`gryph`、`httpbun`、`hcs-861-api`）的 `mise ls --current` 均无 `missing`。

**镜像 clone 带来的信任冲突（已解决）**：`~/workspace/dotfiles` 是 dotfiles 仓库的完整检出，里面有一份 `.config/mise/config.toml` 的副本。mise 向上查找配置时会把 `<clone>/.config/mise/config.toml` 当**项目配置**，未信任时直接 `ERROR` 退出（不是仅告警），该目录下所有 mise 命令都不可用。

走错过一步：把 `trusted_config_paths = ["~/workspace/dotfiles"]` 写进 config.toml（commit `60f578f`）——它是 global-only 设置，而这份文件本身会被复制进 clone，于是每个命令都打 4 行「trusted_config_paths in non-global config is ignored」。最终方案（commit `aa8f5ee`）：在 `0_globals.zsh` 设 `export MISE_TRUSTED_CONFIG_PATHS="$HOME/workspace/dotfiles"`，环境变量不随文件复制进项目树，效果相同且随 dotfiles 版本化。验证：clone 目录下 `mise ls` 退出码 0、无 WARN/ERROR，`node -v` 正常；本机 state 里的 `mise trust` 记录已撤销，说明仅靠该变量生效。chezmoi 源目录用 `dot_config/` 前缀，不再命中这条规则——这是换 chezmoi 的一个附带收益。

**遗留（阻塞「彻底删 asdf」）**：

1. `~/.asdf` 与 `~/.local/bin/asdf` 仍在磁盘，作为回滚保留。
2. `~/.config/yadm/bootstrap.d/asdf/install.sh` 仍会克隆 asdf v0.13.1 —— 阶段 3 必须改成 mise，否则新机器两套并存。
3. ghostty 是**搬运**而非构建：新机器执行 `mise install ghostty` 会失败。要真正可复现，得先解决 zig 0.15.2（mise 可装）与 zig 包拉取的 400（直连慢、代理报错）。
4. 两个 venv（`openjiuwen/jiuwenswarm`、`PPTutor`）的 `pyvenv.cfg` 仍指向 `~/.asdf/installs/python/3.12.8/bin`；`~/.asdf` 未删所以仍可用，删 asdf 前必须重建。


### 阶段 2：chezmoi 接管纯文件（不含脚本）

```bash
chezmoi init                                    # 只建配置，不 apply
chezmoi add ~/.zshrc ~/.gitconfig ~/.ideavimrc ~/.vimrc ~/.p10k.zsh ...
chezmoi -n -v apply                             # 逐条比对
chezmoi diff && chezmoi status && chezmoi verify
```

要点：
- `chezmoi add` 自动生成 `dot_`/`private_`/`executable_` 前缀，**不要手工 mv**（P2 提到的 9 个 755 文件会丢位）。
- `.ssh/config` 用 `private_dot_ssh/private_config`，强制 600。注意 chezmoi 只有 `644/755/600/700/444/555/400/500` 几档权限，且默认按 umask 建目录——umask 为 002 时建议在配置里显式 `umask = 0o022`。
- `.gitignore` 会同时是「受管目标文件」和「源仓库的 git 忽略规则」，两者同名不同义，最容易踩。
- 历史与 remote：`chezmoi init <url>` 在源目录已有 `.git` 时不 clone；但旧历史承载的是 `$HOME` 相对路径，不适合直接复用。建议同一 remote 开 `git checkout --orphan chezmoi` 后重建 `dot_*` 结构首提交。

### 阶段 3：脚本（bootstrap → run_once_）

`~/.config/yadm/bootstrap` + `bootstrap.d/*` 换成 `.chezmoiscripts/run_once_before_NN-*.sh`。文档语义：`run_` 每次 apply 都跑、`run_once_` 按内容哈希只跑一次、`run_onchange_` 内容变了才跑；均按字母序执行；**脚本必须幂等**；dry-run 下不执行（[use-scripts](https://www.chezmoi.io/user-guide/use-scripts-to-perform-actions/)）。用组合前缀 `run_once_before_` 可避免与文件更新按字母序交错（[application-order](https://www.chezmoi.io/reference/application-order/)）。

现有 7 个脚本的处置（任一 `run_once_` 失败会中止整次 apply，必须逐个处理）：

| 脚本 | 现状评估 | 处置 |
|---|---|---|
| `asdf/install.sh` | 有 `[ -d ~/.asdf ]` 守卫，幂等，但装的是 0.13.1 | 删除 |
| `cacerts/install.sh` | 只 echo 用法；**无执行位，当前 bootstrap 根本不会跑它** | 删除或改 echo |
| `docker/install.sh` | 每次 `apt remove` + `apt install`，**非幂等**，且需 sudo | 移出 chezmoi，写进 README 手工执行 |
| `nexus/install.sh` | `read -p` 交互 + `cd "$(dirname "$0")"`（chezmoi 临时目录下语义失效） | 去交互后改 `run_onchange_`，或移出 |
| `starship/install.sh` | `#!/bin/sh` + 顶层 `return`，**dash 下必失败** | 重写为 `command -v starship && exit 0` |
| `zsh/install.sh` | 顶层 `return`；oh-my-zsh 装机脚本会改 `~/.zshrc`，与受管的 `dot_zshrc` 打架 | 改为只 clone 不改 zshrc，或把 `~/.oh-my-zsh` 交给 `.chezmoiexternal` archive |
| `wsl/wsl-hosts.sh` + `.service` | `.service` 的 `ExecStart` 硬编码 `/home/dsun/.config/yadm/bootstrap.d/wsl/wsl-hosts.sh` | 改路径，或并入一个 `run_onchange_` 脚本 |

建议跑法：第一批只迁纯文件（阶段 2），脚本单独一轮加；需要「一条失败不中断」时用 `--keep-going`。

### 阶段 4：三个未纳管对象

**D1. zellij** — 纳入 `config.kdl`、`layouts/**`、`tools/*`（7 个都是 755，必须 `executable_`）、`AGENTS.md`；**不纳入** `backups/`（96M）、`tools/__pycache__/`、两个 `config.kdl.*.bak`。顺序：先 `rm` 掉 bak 与 `__pycache__`，再 `chezmoi add ~/.config/zellij`，最后在 `.chezmoiignore` 加 `backups/` 兜底（或把 backups 迁到 `~/.local/state/` 下）。
`plugins/*.wasm`（4 个，7.8M）用 `.chezmoiexternal.toml`：条目路径相对该文件所在目录，`type = "file"` + release URL + 可选 `checksum.sha256`（[chezmoiexternal](https://www.chezmoi.io/reference/special-files/chezmoiexternal-format/)）。被 external 声明的目标不要再用 `chezmoi add` 管（implicit 目录会冲突）。

**D2. nvim** — `.chezmoiignore` 里写 `.config/nvim`，继续由它自己的仓库管。若想让 chezmoi 声明「这个目录必须存在」，用 `git-repo` 型 external；但文档明确「delegates management of the directory to git. chezmoi cannot manage any other files in that directory」，且内容不会出现在 `diff`/`dump`，会出现在 `unmanaged` 里（[include-files-from-elsewhere](https://www.chezmoi.io/user-guide/include-files-from-elsewhere/)）。本次场景建议就是忽略 + 一份 README 说明。

**D3. wezterm（Windows）** — 分两种情况，先确认再动：

- 若 Windows 侧读的是 `\\wsl.localhost\<distro>\home\dsun\.config\wezterm\wezterm.lua`：WSL 侧 `dot_config/wezterm/wezterm.lua` 即真源，Windows 侧无需 chezmoi。
- 若 Windows 侧有自己的 `%USERPROFILE%\.config\wezterm\wezterm.lua`：Windows 也装 chezmoi（`winget install twpayne.chezmoi`），同一 remote 各自 `chezmoi init`，源目录默认 `%USERPROFILE%\.local\share\chezmoi`。**不要**用 `-S \\wsl.localhost\…` 指向 WSL 内的源目录，该组合有已知 panic（[issue #4522](https://github.com/twpayne/chezmoi/issues/4522)）。
  分叉靠三层：`.chezmoiignore`（整文件/整目录）→ `.tmpl`（`{{ if eq .chezmoi.os "windows" }}`）→ `.chezmoidata/`。注意 yadm 把 WSL 报成 `WSL`，chezmoi 的 `.chezmoi.os` 恒为 `linux`，WSL 要靠 `.chezmoi.kernel.osrelease` 里含 `microsoft` 判断。

未确认（**未验证**）：Windows 侧 `C:\Users\<redacted-work-id>\.config\wezterm\` 不存在，而 wezterm 在运行且报字体配置错误，说明它加载了某个含 `LXGW WenKai Mono Term4` 的配置。settle：Windows 上 `echo %WEZTERM_CONFIG_FILE%`，并检查快捷方式是否带 `--config-file`。同理 PowerShell profile 的真实落点（`Documents` 下无 `PowerShell/`）也待确认 `$PROFILE`。

### 阶段 5：拆除 tmux / yadm / asdf

tmux（顺序重要）：
1. `yadm rm -r --cached .tmux .tmux.conf` → 提交（此步在 yadm 退役前做）。
2. 迁移其余文件到 chezmoi 时**不要** add tmux。
3. `rm -rf ~/.tmux ~/.tmux.conf` —— chezmoi 不会替你删（结论 5）。
4. 改 `.zshrc` 的 `plugins=(...)`，去掉 `tmux`（同时也去 `asdf`）；改动要落在 chezmoi 源里的 `dot_zshrc`。

yadm 退役：`yadm` 可先保留一段时间作为只读备份；确认 chezmoi `verify` 通过、`yadm diff` 无意外后，再卸载 yadm 并删 `~/.local/share/yadm/`。
回滚：`chezmoi purge`（清源/配置/缓存/状态，**不还原目标文件**）→ `yadm checkout -- .` 或 `yadm reset --hard pre-chezmoi`。

## 对照表

### yadm → chezmoi

| 概念 | yadm（现状） | chezmoi（目标） |
|---|---|---|
| 工作区 | work-tree `$HOME`，git dir `~/.local/share/yadm/repo.git` | dest `$HOME`，source `~/.local/share/chezmoi` |
| 源命名 | 与目标同路径（`.zshrc`、`.ssh/config`） | 属性前缀（`dot_zshrc`、`private_dot_ssh/private_config`） |
| 纳管 | `yadm add`（git 直接跟踪真实文件） | `chezmoi add`（复制为 `dot_*`，源是副本） |
| 编辑 | 直接改 `~/.zshrc` 即改受管文件 | `chezmoi edit` / 改完 `chezmoi add` 回写，否则漂移 |
| 清单 | `yadm list -a` | `chezmoi managed` |
| 条件文件 | `foo##os.Linux`、`foo##class.Work` → 自动建符号链接 | `foo.tmpl` + `.chezmoi.os`/`.hostname`/`.kernel.osrelease`；**`class` 无对应物**，用 `[data] class=` |
| 加密 | `yadm encrypt` 生成**单个** archive | 逐文件 `encrypted_*.age`（`chezmoi add --encrypt`） |
| 忽略 | `.gitignore`（同时是 `~/.gitignore` 目标） | `.chezmoiignore`（匹配**目标路径**，永远按模板执行） |
| 引导 | `bootstrap` + `bootstrap.d/*` | `.chezmoiscripts/run_once_before_*.sh` |
| 权限 | git mode + 自动收紧 `.ssh` | `private_`/`executable_`/`readonly_`，只有固定几档 |
| 子模块 | `git submodule` | `.chezmoiexternal`（`git-repo`/`archive`） |

### asdf → mise（11 行）

| 工具 | asdf 插件 | mise backend | 迁移动作 | 风险 |
|---|---|---|---|---|
| nodejs 26.5.0 | asdf-vm/asdf-nodejs | `core:node` | `mise use -g node@26.5.0` | 名称 `nodejs`→`node`；npm 全局包需重装 |
| java oracle-17.0.12 | halcyon/asdf-java | `core:java` | `mise use -g java@oracle-17.0.12` | 同一 URL/sha256；`JAVA_HOME` 由未设变为由 mise 设置，Gradle/IDE 需重启；Oracle 许可自行确认 |
| maven 3.9.9 | halcyon/asdf-maven | `aqua:apache/maven` | `mise use -g maven@3.9.9` | **实测可取**：aqua 拉到归档包，安装成功 |
| lazydocker 0.25.2 | comdotlinux/asdf-lazydocker | `aqua:jesseduffield/lazydocker` | `mise use -g lazydocker@0.25.2` | 低 |
| python 3.12.8 | danhper/asdf-python | `core:python` | `mise use -g python@3.12.8` | 改用 python-build-standalone 预编译；attestation 校验在本机失败，已关；两个 venv 待重建 |
| golang 1.26.3 | asdf-community/asdf-golang | `core:go` | `mise use -g go@1.26.3` | 名称 `golang`→`go`（项目里的 `golang` 条目 mise 能识别） |
| bun 1.3.14 | cometkim/asdf-bun | `core:bun` | `mise use -g bun@1.3.14` | 低 |
| neovim stable | richin13/asdf-neovim | `vfox:jdx/vfox-neovim` / `aqua:neovim/neovim` | 钉 `neovim@0.12.5` | **实测：mise 无 `stable`**（远端最高 0.12.6），按 asdf 当时解析值钉 0.12.5 |
| lua 5.5.1 | Stratus3D/asdf-lua | `vfox:jdx/vfox-lua` | `mise use -g lua@5.5.1` | **实测存在** |
| zig 0.17.0 | cheetah/asdf-zig | `core:zig` | `mise use -g zig@0.17.0` | 低；但它是 ghostty 插件的构建依赖，且 ghostty 1.3.1 要 zig **0.15.2** |
| ghostty 1.3.1 | ilvez/asdf-ghostty | **无 registry 条目**，必须 asdf 插件 | `mise plugins install ghostty <git-url>` | 插件下载/签名校验通过，**构建失败**（见阶段 1 偏差表）；当前由 asdf 已构建目录搬运而来 |

mise 的其他关键事实：asdf 插件生态作为 legacy backend 保留但「registry accepts no new tools backed by them」（[asdf-legacy-plugins](https://mise.jdx.dev/asdf-legacy-plugins.html)）；mise 不共享 asdf 的安装目录，11 套工具链会全部重新下载；`mise doctor` 是验证闸门，退出码 1 表示有问题；不存在 `MISE_ASDF_COMPAT` 这个变量。

## 风险与待定问题

1. ~~**真源未定**（P1）~~ **已解决**（2026-12-02）：以 `$HOME` 为真源，`801c6ba` + tag `pre-chezmoi` 收口，镜像 clone 已快进。剩余小问题：`~/workspace/dotfiles` 落在 yadm work-tree 内，任何 `yadm add -A` 都会把整个 clone 吸进去，迁移期只能用 `-u` 或显式路径。
2. **`.config/nvim` 的 19M/341 文件**：确认独立仓库可行，但 chezmoi 侧需要在 `.chezmoiignore` 里显式排除，否则 `unmanaged` 列表会很长（**推测**：不影响 apply 性能）。
3. **Windows wezterm 实际加载哪份 lua**：**未验证**，见 D3 的 settle 方法。这决定 Windows 侧是否需要 chezmoi。
4. ~~**`stable` 语义**~~ **已解决**（2026-12-02）：mise 无 `stable` 别名，全局与项目里都钉成 `0.12.5`。代价是 `stable` 随上游滚动时要手工升版本。
5. **CRLF**：chezmoi 官方无专门章节。**推测**靠源仓库 `.gitattributes`（如 `* -text`）+ chezmoi 字节写入规避。settle：Windows checkout 后对 `Microsoft.PowerShell_profile.ps1` 做 `file` / `cmp`。
6. **`sudo` 类脚本在 apply 下失败**：`run_once_*` 失败会中止整次 apply，可能留下半完成状态。**未验证** `--keep-going` 的容错边界；建议脚本单独一轮、先跑 `-n`。
7. **zellij `aw` 抓 PATH 的方式**：`zsh -ic 'print -r -- $PATH' | tail -1`。**已实测**：接入 mise 后该命令仍只输出 1 行，`mise activate` 不污染 stdout，无需 `--quiet`。若将来 activate 打印提示，可用 `mise activate zsh --quiet`。
8. **仓库目录本身在 `$HOME` 内**：`~/workspace/dotfiles/**` 落在 yadm 的 work-tree 里。**已缓解**（2026-12-02）：`~/.gitignore` 加了 `workspace/dotfiles/`、`.local/share/chezmoi/`、`.local/share/yadm/`（commit `8a93827`）。chezmoi 接管 `$HOME` 后同理，`.chezmoiignore` 仍需排除这类路径。
9. **镜像 clone 存废**（复盘 P4，待决策）：`~/workspace/dotfiles` 与 `$HOME` 是同一 remote 的两份工作副本。本次会话四类事故——mise 信任告警、三处文件漂移、`yadm add -A` 误吸、`yadm status -uall` 扫全盘——其中三类由它引起。候选：① 删掉，`$HOME` 作唯一工作副本（本文档需另找载体，如 issue 附件）；② 搬出 `$HOME`（问题会全部消失，但 `/srv` 类路径需要 root）；③ 保留，继续用 `.gitignore` + `MISE_TRUSTED_CONFIG_PATHS` 兜底。留给 `/grill-with-docs` 定。

## 来源

chezmoi：[concepts](https://www.chezmoi.io/reference/concepts/)、[apply](https://www.chezmoi.io/reference/commands/apply/)、[init](https://www.chezmoi.io/reference/commands/init/)、[destroy](https://www.chezmoi.io/reference/commands/destroy/)、[forget](https://www.chezmoi.io/reference/commands/forget/)、[source state attributes](https://www.chezmoi.io/reference/source-state-attributes/)、[application order](https://www.chezmoi.io/reference/application-order/)、[.chezmoiignore](https://www.chezmoi.io/reference/special-files/chezmoiignore/)、[.chezmoiremove](https://www.chezmoi.io/reference/special-files/chezmoiremove/)、[.chezmoiexternal](https://www.chezmoi.io/reference/special-files/chezmoiexternal-format/)、[.chezmoiscripts](https://www.chezmoi.io/reference/special-directories/chezmoiscripts/)、[use scripts](https://www.chezmoi.io/user-guide/use-scripts-to-perform-actions/)、[include files from elsewhere](https://www.chezmoi.io/user-guide/include-files-from-elsewhere/)、[age](https://www.chezmoi.io/user-guide/encryption/age/)、[design FAQ](https://www.chezmoi.io/user-guide/frequently-asked-questions/design/)、[Windows](https://www.chezmoi.io/user-guide/machines/windows/)、[issue #4522](https://github.com/twpayne/chezmoi/issues/4522)、源码 v2.74.2（`internal/chezmoi/sourcestate.go`、`internal/cmd/config.go`）。

mise：[comparison to asdf](https://mise.jdx.dev/dev-tools/comparison-to-asdf.html)、[settings](https://mise.jdx.dev/configuration/settings.html)、[asdf backend](https://mise.jdx.dev/dev-tools/backends/asdf.html)、[asdf legacy plugins](https://mise.jdx.dev/asdf-legacy-plugins.html)、[shims](https://mise.jdx.dev/dev-tools/shims.html)、[activate](https://mise.jdx.dev/cli/activate.html)、[doctor](https://mise.jdx.dev/cli/doctor.html)、[trust](https://mise.jdx.dev/cli/trust.html)、[registry](https://mise.jdx.dev/registry.html)、[java](https://mise.jdx.dev/lang/java.html)、[python](https://mise.jdx.dev/lang/python.html)、[FAQ](https://mise.jdx.dev/faq.html)、[troubleshooting](https://mise.jdx.dev/troubleshooting.html)、[mise-java catalog](https://mise-java.jdx.dev/jvm/ga/linux/x86_64.json)。

yadm：`man yadm`（3.2.2）、[yadm.1](https://github.com/yadm-dev/yadm/blob/master/yadm.1)。asdf：[core](https://asdf-vm.com/manage/core.html)。
