#!/usr/bin/env python3
#
# Copyright 2025-2026 Wells Consulting. All rights reserved.
#
# Shared by our projects. Change it in DevProcess and run its sync.sh, not here.
#
"""Remember where a branch came from, and check its commit trailer.

    manage-branch.py [--root DIR] set [branch] [--reference CODE] [--record PATH]
                     [--bundle PATH] [--base REF] [--kind KIND] [--replace]
    manage-branch.py [--root DIR] show [branch]
    manage-branch.py [--root DIR] clear [branch]
    manage-branch.py [--root DIR] check-message FILE [--branch BRANCH]

The metadata is local to the clone, in devprocess-branches.jsonl in the .git
folder every worktree shares. --record is a tracked document on main, such as
Documents/Findings/player-audio.md. --bundle is the local diagnostics bundle
or crash report and can point at an ignored folder.

A ticket reference needs no --record. A diagnostics or other reference does,
because the bundle folder is ignored and deleted when the issue closes.

check-message is for the commit-msg hook. When the current branch has a
reference, the commit message must carry the matching trailer:

    Diagnostics: TWC4EP
    Issue: 1234
    Reference: ABC123
"""

from __future__ import annotations

import argparse
import fcntl
import json
import os
import re
import subprocess
import sys
import time

LOG_NAME = "devprocess-branches.jsonl"

# Git sets these for hooks, and they would point the commands below at another
# index or repository
GIT_VARIABLES = ("GIT_DIR", "GIT_INDEX_FILE", "GIT_WORK_TREE", "GIT_PREFIX")

REFERENCE = re.compile(r"^[A-Z0-9]{2,12}$")
TRAILERS = {
    "diagnostics": "Diagnostics",
    "issue": "Issue",
    "other": "Reference",
}
KINDS = tuple(TRAILERS)


def environment(**extra):
    values = {name: value for name, value in os.environ.items() if name not in GIT_VARIABLES}
    values.update(extra)
    return values


def git(root, *arguments):
    return subprocess.run(
        ["git", "-C", root, *arguments],
        check=True,
        capture_output=True,
        text=True,
        env=environment(),
    ).stdout


def current_branch(root):
    result = subprocess.run(
        ["git", "-C", root, "symbolic-ref", "--quiet", "--short", "HEAD"],
        capture_output=True,
        text=True,
        env=environment(),
    )
    return result.stdout.strip() if result.returncode == 0 else ""


def log_path(root):
    folder = git(root, "rev-parse", "--path-format=absolute", "--git-common-dir").strip()
    return os.path.join(folder, LOG_NAME)


def read_records(root):
    try:
        with open(log_path(root), encoding="utf-8") as file:
            lines = file.readlines()
    except FileNotFoundError:
        return {}

    records = {}
    for line in lines:
        try:
            entry = json.loads(line)
        except json.JSONDecodeError:
            # A run killed in the middle of a write
            continue
        if not isinstance(entry, dict):
            continue
        branch = entry.get("branch")
        if not branch:
            continue
        if entry.get("cleared"):
            records.pop(branch, None)
        else:
            records[branch] = entry
    return records


def append_record(root, entry):
    with open(log_path(root), "a", encoding="utf-8") as file:
        # Two worktrees can update their branches at the same time
        fcntl.flock(file, fcntl.LOCK_EX)
        file.write(json.dumps(entry, ensure_ascii=False, sort_keys=True) + "\n")


def infer_kind(reference):
    if reference.isdigit():
        return "issue"
    if len(reference) == 6 and reference.isalnum():
        return "diagnostics"
    return "other"


def normalize_reference(value):
    reference = value.strip().upper()
    if not REFERENCE.fullmatch(reference):
        raise ValueError(f"reference '{value}' must be 2-12 letters or digits")
    return reference


def normalize_record(root, value):
    path = value.replace("\\", "/")
    if os.path.isabs(path):
        raise ValueError(f"--record '{value}' must be relative to the repo root")
    path = os.path.normpath(path)
    if path in (".", "..") or path.startswith("../"):
        raise ValueError(f"--record '{value}' must stay inside the repo")
    ignored = subprocess.run(
        ["git", "-C", root, "check-ignore", "--quiet", "--", path],
        env=environment(),
    )
    if ignored.returncode == 0:
        raise ValueError(f"--record '{path}' is ignored by git; point it at a tracked document")
    return path


def check_branch_reference(branch, reference):
    slug = branch.split("/", 1)[1] if "/" in branch else branch
    prefix = reference.lower() + "-"
    if not slug.startswith(prefix):
        raise ValueError(
            f"branch '{branch}' must start its slug with its reference: {prefix}<slug>"
        )


def command_set(arguments):
    root = arguments.root
    branch = arguments.branch or current_branch(root)
    if not branch:
        raise ValueError("no current branch; name one")
    if arguments.replace:
        entry = {}
    else:
        entry = dict(read_records(root).get(branch, {}))
    entry["branch"] = branch
    entry["time"] = int(time.time())
    if arguments.base is not None:
        entry["base"] = arguments.base
    if arguments.reference is not None:
        reference = normalize_reference(arguments.reference)
        entry["reference"] = reference
        entry["kind"] = arguments.kind or infer_kind(reference)
        check_branch_reference(branch, reference)
    elif arguments.kind is not None:
        if not entry.get("reference"):
            raise ValueError("--kind needs --reference")
        entry["kind"] = arguments.kind
    if arguments.record is not None:
        entry["record"] = normalize_record(root, arguments.record)
    if arguments.bundle is not None:
        entry["bundle"] = arguments.bundle

    reference = entry.get("reference")
    kind = entry.get("kind")
    if reference and kind in ("diagnostics", "other") and not entry.get("record"):
        raise ValueError(f"{kind} reference {reference} needs --record with its tracked document")
    append_record(root, entry)
    return 0


def command_show(arguments):
    root = arguments.root
    branch = arguments.branch or current_branch(root)
    if not branch:
        raise ValueError("no current branch; name one")
    entry = read_records(root).get(branch)
    if entry is None:
        print(f"No branch metadata for {branch}.")
        return 0

    print(entry["branch"])
    if entry.get("reference"):
        print(f"  reference: {entry['reference']} ({entry.get('kind', 'other')})")
    if entry.get("record"):
        print(f"  record: {entry['record']}")
    if entry.get("bundle"):
        print(f"  bundle: {entry['bundle']}")
    if entry.get("base"):
        print(f"  base: {entry['base']}")
    return 0


def command_clear(arguments):
    root = arguments.root
    branch = arguments.branch or current_branch(root)
    if not branch:
        raise ValueError("no current branch; name one")
    append_record(root, {"time": int(time.time()), "branch": branch, "cleared": True})
    return 0


def command_check_message(arguments):
    root = arguments.root
    branch = arguments.branch or current_branch(root)
    if not branch:
        return 0
    entry = read_records(root).get(branch)
    if not entry or not entry.get("reference"):
        return 0

    reference = entry["reference"]
    kind = entry.get("kind", "other")
    label = TRAILERS[kind]
    found = False
    with open(arguments.file, encoding="utf-8") as file:
        for line in file:
            line = line.rstrip("\n")
            if line.startswith("#"):
                continue
            match = re.match(rf"^{re.escape(label)}:\s*(.+)$", line)
            if match is None:
                continue
            values = [
                value.strip().upper()
                for value in re.split(r"[,\s]+", match.group(1))
                if value.strip()
            ]
            if reference in values:
                found = True
                break
    if found:
        return 0

    print(f"Branch {branch} tracks {kind} {reference}.", file=sys.stderr)
    print(file=sys.stderr)
    print("Add this line to the commit message:", file=sys.stderr)
    print(file=sys.stderr)
    print(f"    {label}: {reference}", file=sys.stderr)
    print(file=sys.stderr)
    return 1


# MARK: - Main


def main():
    parser = argparse.ArgumentParser(description="Remember where a branch came from.")
    parser.add_argument("--root", default=".")
    commands = parser.add_subparsers(dest="command", required=True)

    set_parser = commands.add_parser("set")
    set_parser.add_argument("branch", nargs="?")
    set_parser.add_argument("--reference")
    set_parser.add_argument("--record")
    set_parser.add_argument("--bundle")
    set_parser.add_argument("--base")
    set_parser.add_argument("--kind", choices=KINDS)
    set_parser.add_argument("--replace", action="store_true")
    set_parser.set_defaults(run=command_set)

    show = commands.add_parser("show")
    show.add_argument("branch", nargs="?")
    show.set_defaults(run=command_show)

    clear = commands.add_parser("clear")
    clear.add_argument("branch", nargs="?")
    clear.set_defaults(run=command_clear)

    check = commands.add_parser("check-message")
    check.add_argument("file")
    check.add_argument("--branch")
    check.set_defaults(run=command_check_message)

    arguments = parser.parse_args()
    try:
        return arguments.run(arguments)
    except subprocess.CalledProcessError as error:
        print(f"manage-branch: {' '.join(error.cmd)} failed: {(error.stderr or '').strip()}", file=sys.stderr)
        return 2
    except (OSError, ValueError) as error:
        print(f"manage-branch: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
