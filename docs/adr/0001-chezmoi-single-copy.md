# chezmoi 采用单工作副本，文档留在仓库根

2026-12 从 yadm 迁到 chezmoi 时，同一 remote 存在两份工作副本：`$HOME`（yadm 直接管理）和 `~/workspace/dotfiles`（镜像 clone）。镜像 clone 只有约 1.8M、没有独有内容，却引发了 mise 配置误判、三处配置漂移和一次 `yadm add -A` 误吸。决定接管完成后只保留 `~/.local/share/chezmoi` 一份工作副本，仓库根保留 `docs/`、`AGENTS.md`、`GLOSSARY.md`，并用 `.chezmoiroot=home` 把源状态限制在 `home/`；镜像 clone 在文档迁入、提交并推送后删除。背景调研见 `docs/research/2026-12-02-chezmoi-mise-migration.md`。

## Considered Options

- **镜像 clone 搬到 `$HOME` 外**（`/srv`、`/opt`）：仍有两份副本，且需要 root。
- **保留镜像 clone**：继续依赖 `.git/info/exclude` 和 `MISE_TRUSTED_CONFIG_PATHS` 兜底，已证明会干扰 mise 并产生漂移。
- **不迁移 chezmoi**：yadm 可继续用，但放弃权限位、脚本语义和 Windows 分叉等能力；mise 阶段不受影响。

## Consequences

- 删除镜像 clone 会移除当前会话的工作目录，必须先把 `docs/` 和 `AGENTS.md` 迁入源仓库并推送。
- 源状态在 `home/`，`chezmoi add` 的目标是 `home/` 下的路径；仓库根的 `docs/` 和 `AGENTS.md` 不参与 apply。
- yadm 在验收通过前不退役；`bootstrap.d/*` 脚本本轮不迁移。

状态：已接受（2026-12-02）。
