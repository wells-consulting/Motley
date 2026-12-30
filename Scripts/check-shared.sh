#!/bin/bash
#
# Copyright 2025-2026 Wells Consulting. All rights reserved.
#
# Shared by our projects. Change it in DevProcess and run its sync.sh, not here.
#
# Fails when a file copied from DevProcess was edited or deleted here. It only
# reads DevProcess.lock, so it works without DevProcess on the machine.
#
#   Scripts/check-shared.sh             this project
#   Scripts/check-shared.sh <folder>    a project in a folder of this one

set -u

cd "$(dirname "$0")/../${1:-.}" || exit 2

if [ ! -f DevProcess.lock ]; then
    echo "check-shared: no DevProcess.lock in $PWD" >&2
    exit 2
fi

changed=0
while read -r hash path; do
    case "$hash" in
        "" | "#"*) continue ;;
    esac
    if [ ! -f "$path" ]; then
        echo "check-shared: $path is missing" >&2
        changed=1
    elif [ "$(shasum -a 256 "$path" | cut -d ' ' -f 1)" != "$hash" ]; then
        echo "check-shared: $path was edited here" >&2
        changed=1
    fi
done <DevProcess.lock

if [ "$changed" -ne 0 ]; then
    echo "These files come from DevProcess. Make the change in its Shared/ folder, then run its bin/sync.sh on this project." >&2
fi
exit "$changed"
