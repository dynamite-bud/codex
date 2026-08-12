#!/usr/bin/env python3

import re
import subprocess
import sys

STABLE_TAG = re.compile(r"^rust-v(\d+)\.(\d+)\.(\d+)$")


def version(tag: str) -> tuple[int, int, int]:
    match = STABLE_TAG.fullmatch(tag)
    if match is None:
        raise ValueError(f"not a stable Codex release tag: {tag}")
    return tuple(map(int, match.groups()))


def main() -> int:
    if len(sys.argv) not in (2, 3):
        print(f"usage: {sys.argv[0]} CURRENT_TAG [REQUESTED_TAG]", file=sys.stderr)
        return 2

    try:
        current = version(sys.argv[1])
    except ValueError as error:
        print(error, file=sys.stderr)
        return 2

    tags = subprocess.run(
        ["git", "tag", "--list", "rust-v*"],
        check=True,
        stdout=subprocess.PIPE,
        text=True,
    ).stdout.splitlines()
    stable = {tag: version(tag) for tag in tags if STABLE_TAG.fullmatch(tag)}

    if len(sys.argv) == 3 and sys.argv[2]:
        requested = sys.argv[2]
        try:
            requested_version = version(requested)
        except ValueError as error:
            print(error, file=sys.stderr)
            return 2
        if requested not in stable:
            print(f"upstream tag does not exist: {requested}", file=sys.stderr)
            return 2
        if requested_version <= current:
            print(f"requested tag {requested} is not newer than {sys.argv[1]}", file=sys.stderr)
            return 2
        print(requested)
        return 0

    newer = sorted((tag_version, tag) for tag, tag_version in stable.items() if tag_version > current)
    if newer:
        print(newer[0][1])
    return 0


if __name__ == "__main__":
    sys.exit(main())
