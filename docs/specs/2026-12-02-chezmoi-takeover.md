# chezmoi 接管 dotfiles：单副本、纯文件、Linux/WSL

> 已发布：https://github.com/dantesun/dotfiles/issues/1

## 问题陈述

`$HOME` 的配置目前由 yadm 管理，yadm 的 work-tree 直接是 `$HOME`。同一 remote 还存在第二份工作副本 `~/workspace/dotfiles`，它导致 mise 把 clone 内的全局配置误判为项目配置（未信任时直接报错）、实盘与仓库出现漂移、`yadm add -A` 误吸工作副本。用户需要把配置管理迁到 chezmoi，只保留一份工作副本，并且能在不覆盖、不丢文件的前提下验证和回滚。

## 方案

安装 chezmoi，源仓库放在 `~/.local/share/chezmoi`，仓库根保留 `docs/`、`AGENTS.md`、`GLOSSARY.md`，用 `.chezmoiroot=home` 把源状态限制在 `home/`。用 `chezmoi add` 迁移 yadm 当前管理的文件，保留权限位；先 dry-run，再 apply，第二次 apply 必须无变更。zellij 只纳入 config/layouts/tools，nvim 保持独立仓库并忽略，tmux 显式移除。文档迁入并推送后删除镜像 clone。yadm 保留为只读备份；脚本、Windows、secrets、nvim 纳管不在本轮。

## 用户故事

1. 作为机器主人，我希望只保留一份工作副本，这样 mise 不会把第二份 clone 当成项目配置，也不会出现两处编辑漂移。
2. 作为机器主人，我希望在第一次写入前用 `chezmoi diff` / `chezmoi -n -v apply` 看到每一条变更，这样不会静默覆盖现有文件。
3. 作为机器主人，我希望第二次 `chezmoi apply` 不产生任何变更，这样我能确认接管是幂等的。
4. 作为机器主人，我希望 yadm 当前管理的每个文件都被 chezmoi 接管或被明确排除，这样不会丢配置。
5. 作为机器主人，我希望 `.ssh/config` 保持 600，`.ideavimrc` 等可执行文件保持 755，这样权限不会在迁移中丢失。
6. 作为机器主人，我希望 `docs/`、`AGENTS.md`、`GLOSSARY.md` 留在仓库根且不会被 apply 到 `$HOME`，这样文档不会变成目标文件。
7. 作为机器主人，我希望 `AGENTS.md` 不会在 `$HOME` 下生成副本，这样不会覆盖已有文件。
8. 作为机器人读者，我希望仓库根的 `.gitignore` 只负责源仓库，目标 `~/.gitignore` 由 `dot_gitignore` 管理，这样两者不会互相污染。
9. 作为机器主人，我希望 zellij 的 `config.kdl`、`layouts/`、`tools/` 被接管，`backups/`、`*.bak`、`__pycache__` 不入库，这样 96M 备份不会进仓库。
10. 作为机器主人，我希望 nvim 继续由它自己的仓库管理，chezmoi 只忽略它，这样 341 个插件文件不会被吞进来。
11. 作为机器主人，我希望 tmux 从 yadm、磁盘和 zsh 插件列表里移除，因为已经不再使用。
12. 作为机器主人，我希望新 shell 启动后工具仍然来自 mise，且 PATH 中没有 asdf，这样迁移不会破坏现有工具链。
13. 作为机器主人，我希望 yadm 在 chezmoi 验证通过前保持可读，这样出问题时能用 `pre-chezmoi` tag 回滚。
14. 作为机器主人，我希望 secrets、`~/.git-credentials` 不进入源仓库，这样仓库里没有明文凭据。
15. 作为机器主人，我希望 bootstrap 脚本本轮不迁移，这样 `run_once_` 失败不会中止文件接管。
16. 作为机器主人，我希望 Windows/wezterm、zellij wasm、nvim 纳管不在本轮，这样范围可控。
17. 作为机器主人，我希望镜像 clone 在文档推送后才删除，这样当前会话的文档不会丢。
18. 作为机器主人，我希望迁移完成后有一份回滚步骤，这样能回到 `pre-chezmoi`。
19. 作为机器主人，我希望迁移按票推进，每票可独立验证，这样单票失败不会影响已完成的票。
20. 作为机器主人，我希望 `zoxide.zsh` 和本次 mise/补全改动先落基线，这样迁移不会丢掉未跟踪的配置。

## 实现决策

- 源仓库 `~/.local/share/chezmoi`，remote 继续 `https://github.com/dantesun/dotfiles.git`；使用新的 orphan 分支 `chezmoi`，`master` 保留 yadm 时代历史。
- `.chezmoiroot=home`；源状态在 `home/`；仓库根 `docs/`、`AGENTS.md`、`GLOSSARY.md`、`README.md` 不参与 apply。
- 所有目标文件用 `chezmoi add` 生成属性前缀，不手工 `mv`；`.ssh/config` 用 `private_`，可执行文件用 `executable_`。
- 源仓库根 `.gitignore` 只服务 git；目标 `~/.gitignore` 是 `home/dot_gitignore`。
- `.chezmoiignore` 排除 `.config/nvim`、`powershell-profile/`、`.config/yadm/`、zellij `backups/`、`*.bak`、`tools/__pycache__/`、zellij `plugins/*.wasm`（本轮不纳管 wasm）。
- zellij 纳入 `config.kdl`、`layouts/**`、`tools/*`、`AGENTS.md`；`tools/*` 保持可执行。
- tmux：先从 yadm 索引移除并提交，再从磁盘删除，最后从 `dot_zshrc` 的 `plugins=` 去掉 `tmux`；chezmoi 不会自动删除目标文件。
- secrets 与 `~/.git-credentials` 不 add；`.gitconfig` 里的 `credential.helper=store` 保留。
- bootstrap 脚本不迁移；yadm 保留只读，等脚本轮次再退役。
- asdf 已在 2026-12-02 退出 PATH，`.asdf.off` 保留；本 spec 不再处理 asdf 删除。
- 单副本成立后，移除 `0_globals.zsh` 里为镜像 clone 加的 `MISE_TRUSTED_CONFIG_PATHS`。
- 文档迁移顺序：把 `docs/`、`AGENTS.md` 复制进源仓库根 → 提交并推送 `chezmoi` 分支 → 再删除镜像 clone。
- 回滚锚点：tag `pre-chezmoi`（已存在并推送）；`chezmoi purge` 不还原目标文件，回滚用 `yadm reset --hard pre-chezmoi`。

## 测试决策

- **dry-run 闸门**：`chezmoi -n -v apply` 和 `chezmoi diff` 必须在写入前逐条列出变更；这是第一道闸门。
- **幂等闸门**：`chezmoi apply` 连续跑两次；第二次 `chezmoi status` 为空，`chezmoi verify` 退出码 0。
- **归属闸门**：`chezmoi managed` 与 `yadm ls-files` 做差集；差集只允许 tmux、nvim、bootstrap、secrets、powershell-profile、wezterm/wasm 等显式排除项。
- **文档闸门**：`chezmoi managed` 不包含 `docs/` 和 `AGENTS.md`；apply 后 `~/AGENTS.md` 不存在。
- **运行时闸门**：干净环境 `env -i HOME=$HOME TERM=xterm-256color zsh -ic` 下，`command -v` 的工具指向 mise，PATH 无 asdf，`mise doctor` 无问题。
- **回滚闸门**：`pre-chezmoi` tag 在本地与 origin 均存在；在一份临时 `$HOME` 里用 yadm checkout 验证可恢复，不碰真实 `$HOME`。
- 只测外部行为：文件内容/权限、apply 幂等、shell 解析结果；不测 chezmoi 内部实现。

## 不在范围内

- bootstrap 脚本迁移（`run_once_`/`run_onchange_`）。
- Windows/wezterm 与 PowerShell profile。
- zellij wasm 的 `.chezmoiexternal`、`backups/` 迁移。
- nvim 纳入 chezmoi。
- secrets/age 加密。
- yadm 卸载、asdf `.asdf.off` 删除。
- tmux 之外的新工具。

## 补充说明

- 当前 `~/.config/oh-my-zsh/zoxide.zsh` 未被 yadm 跟踪；迁移前先 `yadm add`，否则会漏。
- 当前 `.zshrc`、`0_globals.zsh`、`.config/mise/config.toml` 有未提交改动；先提交基线。
- 调研文档：`docs/research/2026-12-02-chezmoi-mise-migration.md`；ADR：`docs/adr/0001-chezmoi-single-copy.md`；术语：`GLOSSARY.md`。
- 镜像 clone 删除会移除当前会话工作目录，必须在文档推送后执行。
