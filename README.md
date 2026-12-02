# dotfiles

chezmoi 源仓库。源状态在 `home/`；仓库根的 `docs/`、`AGENTS.md`、`GLOSSARY.md` 不参与 apply。

## 新机器

```sh
chezmoi init --branch chezmoi https://github.com/dantesun/dotfiles.git
chezmoi apply
```
