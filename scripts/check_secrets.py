"""Export or compare subscriptions without printing private values."""
import argparse
from datetime import datetime
from itertools import count
import os
from pathlib import Path
import socket
import sys

import yaml


def export_copy(project, desktop):
    data = project.read_bytes()
    host = socket.gethostname().split(".")[0]
    stem = f"secrets-{host}-{datetime.now():%Y%m%d-%H%M%S}"
    for number in count():
        suffix = f"-{number}" if number else ""
        target = desktop / f"{stem}{suffix}.yaml"
        try:
            fd = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        except FileExistsError:
            continue
        try:
            with os.fdopen(fd, "wb") as out:
                out.write(data)
            if target.read_bytes() != data or project.read_bytes() != data:
                raise OSError("Subscription changed or copy verification failed")
        except OSError:
            target.unlink(missing_ok=True)
            raise
        return target


def check(desktop, project):
    for path in (desktop, project):
        try:
            data = yaml.safe_load(path.read_text(encoding="utf-8"))
            if not isinstance(data, dict):
                raise ValueError
        except FileNotFoundError:
            if path == desktop:
                return 0
            print(f"Missing: {path}", file=sys.stderr)
            return 2
        except (OSError, ValueError, yaml.YAMLError):
            print(f"Cannot read or parse: {path}", file=sys.stderr)
            return 2
        if path == desktop:
            candidate = data
    if candidate != data:
        print("secrets.yaml differs: use the project or desktop version?", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--export", action="store_true", help="Export a verified desktop copy")
    desktop = Path.home() / "Desktop"
    project = Path(__file__).resolve().parents[1] / "clash/src/secrets.yaml"
    if parser.parse_args().export:
        print(export_copy(project, desktop))
    else:
        sys.exit(check(desktop / "secrets.yaml", project))
