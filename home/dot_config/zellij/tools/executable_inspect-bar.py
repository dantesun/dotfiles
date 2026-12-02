#!/usr/bin/env python3
"""看一眼状态栏到底长什么样 —— 在一次性 tmux 里起临时 zellij，抓屏后把
首行（bar）按「字符 / 底色 / 字色」三行打印出来。改 tab/mode 样式后跑一次，
不用真的 attach 到自己的会话里试。

    python3 tools/inspect-bar.py                 # 默认 zsh.kdl，1 个 Tab
    python3 tools/inspect-bar.py --tabs 4        # 开 4 个 Tab（看非活动 Tab）
    python3 tools/inspect-bar.py --tabs 11       # 超过 tab_display_count，看截断签
    python3 tools/inspect-bar.py --attention working   # 给活动 Tab 上报状态，看状态灯位置
    python3 tools/inspect-bar.py --line -1       # 打印最后一行（bar 挪到底部时用）

只用标准库；tmux 走独立 socket（-L zjbar-check）、zellij 走独立会话名，
结束时两边都关掉，不碰你正在用的会话。

注意：`zellij --layout X attach --create` 会忽略 --layout（实测，0.46），
所以这里先按 config 的 default_layout 起会话，再用 `zellij action new-tab --layout`
造一个指定布局的 Tab。该布局若自带启动命令（如 icode.kdl 会拉 icode），会真的执行。
"""
import argparse
import os
import re
import subprocess
import sys
import time

SOCK = "zjbar-check"
ZSESSION = "zjbar-check"
TARGET = f"{SOCK}:0.0"

# 命名色（与 layout 里的 color_* 别名对应）。改配色后顺手更新这张表。
BASE = (0x1e, 0x1e, 0x2e)
NAMED = {
    BASE: "B",                 # base       bar 底色
    (0x31, 0x32, 0x44): "S",   # surface0   非活动 Tab 底
    (0xcd, 0xd6, 0xf4): "F",   # text
    (0xa6, 0xad, 0xc8): "s",   # subtext0   非活动 Tab 字 / 时钟
    (0x6c, 0x70, 0x86): "d",   # overlay0   截断标记
    (0xf9, 0xe2, 0xaf): "Y",   # yellow    活动 Tab / 结构模式
    (0xa6, 0xe3, 0xa1): "G",   # green     normal
    (0xf3, 0x8b, 0xa8): "R",   # red       locked
    (0x89, 0xb4, 0xfa): "L",   # blue
    (0xcb, 0xa6, 0xf7): "M",   # magenta
    (0x94, 0xe2, 0xd5): "C",   # cyan
    (0xfa, 0xb3, 0x87): "O",   # orange
}


def tmux(*args: str) -> str:
    return subprocess.run(["tmux", "-L", SOCK, *args],
                          capture_output=True, text=True).stdout


def parse(line: str):
    """→ [(char, fg, bg)]；fg/bg 为 (r,g,b) 或 None。"""
    cells, fg, bg, i = [], None, None, 0
    while i < len(line):
        if line[i] == "\x1b":
            m = re.match(r"\x1b\[([0-9;]*)m", line[i:])
            if not m:
                i += 1
                continue
            ps = [p for p in m.group(1).split(";") if p]
            j = 0
            while j < len(ps):
                if ps[j] == "0":
                    fg = bg = None
                elif ps[j] in ("38", "48") and j + 4 < len(ps) and ps[j + 1] == "2":
                    rgb = tuple(int(x) for x in ps[j + 2:j + 5])
                    if ps[j] == "38":
                        fg = rgb
                    else:
                        bg = rgb
                    j += 4
                j += 1
            i += m.end()
            continue
        cells.append((line[i], fg, bg))
        i += 1
    return cells


def show(line: str, label: str) -> None:
    cells = parse(line)
    while cells and cells[-1][0] == " " and cells[-1][2] in (None, BASE):
        cells.pop()
    print(f"--- {label}  ({len(cells)} cells)")
    print("txt: " + "".join(c[0] for c in cells))
    print("bg : " + "".join(NAMED.get(c[2], "?") if c[2] else "-" for c in cells))
    print("fg : " + "".join(NAMED.get(c[1], "?") if c[1] else "-" for c in cells))
    print("     图例 B=base S=surface Y=黄 G=绿 R=红 L=蓝 M=紫 C=青 O=橙 "
          "s=subtext d=dim ?=未登记")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--layout", default="zsh.kdl")
    ap.add_argument("--tabs", type=int, default=1, help="额外开几个 Tab（总共 tabs+1）")
    ap.add_argument("--line", type=int, default=0, help="打印第几行（bar 在最后一行时用 -1）")
    ap.add_argument("--wait", type=float, default=7.0, help="启动后等几秒再抓")
    ap.add_argument("--attention",
                    help="给某个 Tab 上报智能体状态后抓屏：working|done|failed|needs_you|idle")
    ap.add_argument("--attention-tab", type=int, default=None,
                    help="上报到第几个 Tab（0 起，默认当前活动 Tab）")
    args = ap.parse_args()

    layout = f"/home/dsun/.config/zellij/layouts/{args.layout}"
    env = dict(os.environ, ZELLIJ_SESSION_NAME=ZSESSION)
    try:
        tmux("kill-server")
        tmux("-f", "/dev/null", "new-session", "-d", "-s", SOCK, "-x", "170", "-y", "44", "zsh", "-f")
        time.sleep(0.8)
        tmux("set-option", "-g", "status", "off")
        tmux("send-keys", "-t", TARGET,
             f"TERM=xterm-256color zellij attach --create {ZSESSION}", "Enter")
        time.sleep(args.wait)
        if args.layout != "zsh.kdl":
            subprocess.run(["zellij", "action", "new-tab", "--layout", layout,
                            "--name", args.layout.removesuffix(".kdl")],
                           env=env, capture_output=True)
            time.sleep(2.0)
        for _ in range(args.tabs - 1):
            tmux("send-keys", "-t", TARGET, "M-z")
            time.sleep(1.0)
        if args.attention:
            tab = args.attention_tab if args.attention_tab is not None else args.tabs - 1
            subprocess.run(["zellij", "pipe",
                            f"zjstatus::agent::{args.attention}::tab{tab}"],
                           env=env, capture_output=True)
            time.sleep(1.5)
        time.sleep(1.0)
        lines = tmux("capture-pane", "-p", "-e", "-t", TARGET).split("\n")
        while lines and not parse(lines[-1]):   # 去掉尾部空行，-1 才是真最后一行
            lines.pop()
        idx = args.line if args.line >= 0 else len(lines) + args.line
        if not 0 <= idx < len(lines):
            print(f"没有第 {args.line} 行（共 {len(lines)} 行）", file=sys.stderr)
            return 1
        show(lines[idx], f"line {idx}")
        return 0
    finally:
        subprocess.run(["env", f"ZELLIJ_SESSION_NAME={ZSESSION}",
                        "zellij", "kill-session", ZSESSION],
                       capture_output=True)
        tmux("kill-server")


if __name__ == "__main__":
    sys.exit(main())
