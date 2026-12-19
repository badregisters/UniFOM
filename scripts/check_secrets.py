"""Compare the desktop and project YAML without printing private values."""
from pathlib import Path
import sys

import yaml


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
    sys.exit(check(Path.home() / "Desktop/secrets.yaml",
                   Path(__file__).resolve().parents[1] / "clash/src/secrets.yaml"))
