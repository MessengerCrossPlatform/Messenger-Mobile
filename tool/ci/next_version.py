#!/usr/bin/env python3
"""Вычисляет версию следующей сборки по pubspec.yaml.

Если в последнем коммите версию меняли вручную, она сохраняется: так можно
делать минорные и мажорные релизы. Если версия не менялась, patch и build
увеличиваются на единицу, чтобы у пользователей появилось обновление.
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PUBSPEC = ROOT / "pubspec.yaml"
VERSION_RE = re.compile(
    r"^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)\s*$",
    re.MULTILINE,
)


def parse(text: str) -> tuple[int, int, int, int] | None:
    match = VERSION_RE.search(text)
    return tuple(map(int, match.groups())) if match else None


def previous_pubspec() -> str | None:
    try:
        return subprocess.check_output(
            ["git", "show", "HEAD^:pubspec.yaml"],
            cwd=ROOT,
            text=True,
            stderr=subprocess.DEVNULL,
        )
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


def main() -> None:
    current = parse(PUBSPEC.read_text(encoding="utf-8"))
    if current is None:
        sys.exit("Не удалось прочитать версию из pubspec.yaml")

    previous_text = previous_pubspec()
    previous = parse(previous_text) if previous_text else None
    major, minor, patch, build = current

    if previous is None or current == previous:
        # Обычный коммит без изменения версии. Поднимаем patch, а не только
        # build: SideStore/AltStore сравнивают версию в source.json.
        patch += 1
        build += 1
    else:
        # Версию меняли вручную — уважаем её, но build должен расти.
        same_base = (major, minor, patch) == previous[:3]
        if same_base and build <= previous[3]:
            build = previous[3] + 1

    print(f"name={major}.{minor}.{patch}")
    print(f"build={build}")


if __name__ == "__main__":
    main()
