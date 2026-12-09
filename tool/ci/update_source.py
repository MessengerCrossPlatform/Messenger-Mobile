#!/usr/bin/env python3
"""Обновляет source.json для SideStore/AltStore после сборки IPA."""

from __future__ import annotations

import argparse
import datetime
import json
from pathlib import Path

MAX_DESCRIPTION = 500


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--description", default="")
    parser.add_argument("--ipa", default="messenger.ipa")
    parser.add_argument("--source", default="source.json")
    args = parser.parse_args()

    root = Path(__file__).resolve().parents[2]
    source_path = root / args.source
    ipa_path = root / args.ipa

    data = json.loads(source_path.read_text(encoding="utf-8"))
    apps = data.get("apps")
    if not isinstance(apps, list) or not apps:
        raise SystemExit("В source.json нет списка apps")

    description = args.description.strip()
    if not description:
        description = f"Обновление Messenger {args.version} (build {args.build})."
    if len(description) > MAX_DESCRIPTION:
        description = description[: MAX_DESCRIPTION - 1].rstrip() + "…"

    app = apps[0]
    app["version"] = args.version
    app["versionDate"] = datetime.datetime.now(datetime.timezone.utc).strftime(
        "%Y-%m-%dT%H:%M:%SZ"
    )
    app["versionDescription"] = description
    app["size"] = ipa_path.stat().st_size

    source_path.write_text(
        json.dumps(data, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    main()
