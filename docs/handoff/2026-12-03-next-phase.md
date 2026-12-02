# chezmoi 后续交接：脚本、Windows、secrets

本文件记录 2026-12-02/03 迁移验收后仍待处理的部分。已完成的文件接管见 `docs/specs/2026-12-02-chezmoi-takeover.md` 与 issue #1。

## 已完成并冻结

- `$HOME` 配置文件由 chezmoi 管理，源仓库 `~/.local/share/chezmoi`，分支 `chezmoi`。
- yadm 保留只读，当前 HEAD 为删除 vim/k9s、tmux 后的状态；`pre-chezmoi` tag 指向迁移前快照。
- asdf 已从 PATH 移除，`~/.asdf.off` 作为数据备份保留。
- 镜像 clone `~/workspace/dotfiles` 已删除，不再有第二份工作副本。

## 后续轮次

1. **yadm bootstrap 脚本**
   - 仍在 `~/.config/yadm/bootstrap.d/`，包括 `asdf`、`cacerts`、`docker`、`nexus`、`starship`、`wsl`、`zsh`。
   - 迁移到 chezmoi `run_once_` 前先逐项确认幂等、无 sudo、无交互。
   - `docker`、`nexus` 含 `apt remove/install` 或 `read -p`，不进入自动 apply，保留为 README 手工步骤。
   - `asdf`、`cacerts` 已过期，迁移时删除而不是照搬。

2. **Windows / wezterm**
   - `powershell-profile/` 和 wezterm 配置不在本次范围。
   - 需要单独决定是否按操作系统条件纳入，还是继续留在 yadm/独立仓库。

3. **secrets**
   - `~/.config/zsh/secrets.zsh` 不入库；仓库只保留 `secrets.zsh.example`。
   - 后续若需要跨机同步，使用 age 或 1Password 注入，不把明文放进 chezmoi。

4. **zellij wasm**
   - `config.kdl` 引用的 `plugins/*.wasm` 不入库；换机时需要单独安装或复制，否则插件加载缺文件。
   - 是否改用 `.chezmoiexternal` 下载由后续轮次决定。

5. **nvim**
   - nvim 配置继续留在独立仓库 `~/workspace/nvim`，不纳入 chezmoi。

6. **yadm/asdf 退役**
   - 观察期结束后删除 `~/.asdf.off`。
   - yadm 只读保留，直到确认不再需要 `pre-chezmoi` 回滚；不要向 yadm 写入新配置。

## 回滚

`pre-chezmoi` tag 在源仓库本地与 origin 均存在，可用 `git archive pre-chezmoi` 还原到临时目录，不要直接覆盖真实 `$HOME`。

## 已知事项

- `yadm ls-files` 在迁移期间曾返回空；索引更新后现为 25，`yadm status` 干净。
- GitHub 可能短时间保留已 force-push 的不可达对象；分支与 tag 已不指向旧历史。
