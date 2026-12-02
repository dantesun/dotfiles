#!/usr/bin/env python3
"""找出某个目录下最近使用过的 iCode 聊天会话，打印它的 12 位短 ID。

给 tools/icode-tab.sh 用：启动 icode 前先问一句「这个目录上次聊到哪儿了」，
有就把 -s <短ID> 塞进命令行，等价于手动在 iCode 里翻会话列表挑最新那条。

匹配规则（最长匹配，只向上不向下）：
    · 目录完全一致 → 优先
    · 否则取最近的祖先目录（cwd 以 host + "/" 开头）
    · 多个候选里「路径最长的 host」胜出，同 host 再看 updated_at 最新
    · 在 ~/workspace 启动不会去猜 ~/workspace/git-ai（不做向下查找）

为什么不用 ~/.chrys/sessions/.cache/session_catalog.json：
那个缓存有 300+ KB 且会滞后（实测 catalog 写于 22:29，而会话 22:44 还在更新），
拿它排序会把「刚刚聊过」的会话排到后面。这里直接读每个 session.json 的头部：
文件是 `{"meta": {...}}` 开头，meta 里的 session_id / updated_at / kind /
primary_cwd 都在前 1KB 内，读 8KB 就够，避开了 67MB 那种大文件的全量解析。

用法:
    icode-latest-session.py --cwd /path/to/project     # 打印 12 位短 ID
    icode-latest-session.py --cwd . --json             # 打印匹配项的明细
没有匹配时退出码 1、无输出（调用方按「不恢复」处理）。
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys

HEAD_BYTES = 8192
FIELDS = ("session_id", "updated_at", "kind", "primary_cwd", "last_surface", "title")
_FIELD_RE = {
    name: re.compile(r'"%s"\s*:\s*("(?:[^"\\]|\\.)*")' % name)
    for name in FIELDS
}


def _decode(raw: str) -> str:
    try:
        return json.loads(raw)
    except Exception:
        return ""


def read_meta(path: str) -> dict:
    try:
        with open(path, "rb") as fh:
            head = fh.read(HEAD_BYTES).decode("utf-8", "replace")
    except OSError:
        return {}
    meta = {}
    for name, pattern in _FIELD_RE.items():
        m = pattern.search(head)
        if m:
            meta[name] = _decode(m.group(1))
    return meta


def sessions_root() -> str:
    return os.environ.get("CHRYS_SESSIONS_DIR") or os.path.expanduser("~/.chrys/sessions")


def no_ancestor_roots() -> set[str]:
    """这些目录只允许「完全一致」命中，不向下兜底。

    原因：~ 或 /tmp 上的会话会吞掉它下面所有没有自己会话的目录——从
    /tmp/awtest-proj 启动会恢复到 /tmp 的会话并把工作目录换走，几乎肯定不是你想要的。
    可用 ICODE_RESUME_NO_ANCESTOR（冒号分隔）覆盖，默认追加 $HOME。
    """
    raw = os.environ.get("ICODE_RESUME_NO_ANCESTOR")
    items = raw.split(":") if raw is not None else ["/", "/tmp", "/var/tmp", "/home"]
    roots = {os.path.realpath(p) for p in items if p}
    roots.add(os.path.realpath(os.path.expanduser("~")))
    return roots


def match_kind(host: str, target: str) -> str | None:
    """target 是 host 本身，还是 host 的子目录？返回 exact / ancestor / None。"""
    if not host or host == "/":
        return None
    if host == target:
        return "exact"
    if target.startswith(host.rstrip("/") + "/"):
        return "ancestor"
    return None


def latest_for(cwd: str, root: str, exact_only: bool = False) -> dict | None:
    """按「最长匹配」挑会话：优先目录完全一致，其次最接近的祖先目录。

    同一目录有多个会话时取 updated_at 最新的；嵌套目录时更具体的目录（路径更长）
    压过粗粒度的祖先目录——例如从 picket-code/website 启动，命中 website 而不是
    picket-code。绝不向子目录查找：在 ~/workspace 启动不会去猜 git-ai。
    """
    target = os.path.realpath(cwd)
    deny = no_ancestor_roots()
    best = None
    best_key: tuple[int, str] | None = None
    try:
        entries = os.scandir(root)
    except OSError:
        return None
    with entries:
        for entry in entries:
            if not entry.is_dir() or entry.name.startswith("."):
                continue
            meta = read_meta(os.path.join(entry.path, "session.json"))
            if not meta.get("session_id") or meta.get("kind") != "chat":
                continue
            host = os.path.realpath(meta.get("primary_cwd") or "")
            kind = match_kind(host, target)
            if kind is None or (exact_only and kind != "exact"):
                continue
            if kind == "ancestor" and host in deny:
                continue
            meta = dict(meta, match=kind)
            # 具体目录优先（路径越长越具体），同目录再看时间
            key = (len(host), meta.get("updated_at", ""))
            if best_key is None or key > best_key:
                best, best_key = meta, key
    return best


def short_id(session_id: str) -> str:
    return session_id.replace("-", "")[:12]


def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("--cwd", default=".")
    ap.add_argument("--root", default=None)
    ap.add_argument("--json", action="store_true")
    ap.add_argument(
        "--exact",
        action="store_true",
        help="只认目录完全一致的会话，不做祖先目录匹配",
    )
    args = ap.parse_args(argv)

    best = latest_for(args.cwd, args.root or sessions_root(), exact_only=args.exact)
    if not best:
        return 1
    if args.json:
        out = dict(best)
        out["short_id"] = short_id(best["session_id"])
        print(json.dumps(out, ensure_ascii=False, indent=2))
    else:
        print(short_id(best["session_id"]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
