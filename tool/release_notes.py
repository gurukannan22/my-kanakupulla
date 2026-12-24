"""Prints what changed since the last release, one line for each merge.

Usage: python3 tool/release_notes.py
Pull request titles become public release notes, without their Jira key.
"""

import re
import subprocess

MAX_LINES = 8


def git(*args):
    return subprocess.run(
        ["git", *args], check=True, capture_output=True, text=True
    ).stdout


def title(message):
    """The pull request title of a merge or squash commit, else its subject."""
    lines = [line.strip() for line in message.splitlines() if line.strip()]
    if not lines:
        return ""
    text = lines[0]
    if text.startswith("Merge "):
        if len(lines) < 2:
            return ""
        text = lines[1]
    text = re.sub(r"\s*\(#\d+\)$", "", text)
    text = re.sub(r"^(KANA-\d+[\s,:]*)+", "", text).strip()
    return text[:1].upper() + text[1:200]


def notes(messages):
    seen = dict.fromkeys(filter(None, map(title, messages)))
    return "\n".join(f"• {line}" for line in list(seen)[:MAX_LINES])


def main():
    tags = git("tag", "--merged", "HEAD", "--list", "v*", "--sort=-v:refname").split()
    since = [f"{tags[0]}..HEAD"] if tags else ["-1", "HEAD"]
    log = git("log", "--first-parent", "--format=%B%x00", *since)
    print(notes(log.split("\0")) or "• Fixes and improvements")


if __name__ == "__main__":
    main()
