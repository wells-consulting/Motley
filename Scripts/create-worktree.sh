#!/bin/bash
#
# Copyright 2025-2026 Wells Consulting. All rights reserved.
#
# Shared by our projects. Change it in DevProcess and run its sync.sh, not here.
#
# Creates a branch and its worktree, with the branch name in the directory:
#
#   Scripts/create-worktree.sh [options] <type>/<slug> [base]
#
#   Scripts/create-worktree.sh feature/offline-downloads
#   Scripts/create-worktree.sh --reference 1234 fix/1234-library-scroll
#   Scripts/create-worktree.sh --reference TWC4EP --record Documents/Findings/player-audio.md fix/twc4ep-player-audio
#   Scripts/create-worktree.sh fix/tvos-settings-focus corktree/main
#
# feature/offline-downloads becomes ~/Sources/Worktrees/<Project>-feature-offline-downloads
# when ~/Sources/Worktrees exists, otherwise ../<Project>-feature-offline-downloads
# beside the main checkout, on a new local branch cut from base. Base defaults
# to github/main when that ref exists, otherwise main. Nothing is fetched here,
# so fetch first when the base should be current.
#
# Types: feature, fix, refactor, chore, docs, spike, release. The slug is
# lowercase kebab-case, 2-4 parts, with no other slash in it. A release slug
# may carry dots, like release/2.5.0.
#
# --reference CODE adds a ticket or diagnostics reference to the branch metadata
# and requires the slug to start with it. --record is the tracked document on
# main that holds the findings; a non-ticket reference needs one. --bundle is
# the local bundle or crash report, kept only in the sidecar.

set -eu

usage() {
    echo "usage: Scripts/create-worktree.sh [--reference CODE] [--record PATH] [--bundle PATH] <type>/<slug> [base]" >&2
    echo "types: feature fix refactor chore docs spike release" >&2
    exit 2
}

fail() {
    echo "$1" >&2
    exit 1
}

branch=""
base=""
reference=""
record=""
bundle=""

while [ $# -gt 0 ]; do
    case "$1" in
        --reference)
            [ $# -ge 2 ] || usage
            reference=$2
            shift 2
            ;;
        --record)
            [ $# -ge 2 ] || usage
            record=$2
            shift 2
            ;;
        --bundle)
            [ $# -ge 2 ] || usage
            bundle=$2
            shift 2
            ;;
        --help | -h)
            usage
            ;;
        --*)
            fail "Unknown option: $1"
            ;;
        *)
            if [ -z "$branch" ]; then
                branch=$1
            elif [ -z "$base" ]; then
                base=$1
            else
                usage
            fi
            shift
            ;;
    esac
done

[ -n "$branch" ] || usage

case "$branch" in
*/*) ;;
*) fail "Branch '$branch' needs a type folder: feature/<slug>, fix/<slug>, ..." ;;
esac

type=${branch%%/*}
slug=${branch#*/}

case "$type" in
feature | fix | refactor | chore | docs | spike | release) ;;
*) fail "Unknown type '$type'. Use one of: feature fix refactor chore docs spike release." ;;
esac

case "$slug" in
*/*) fail "Only one slash in the name: $type/<slug>." ;;
esac

case "$type" in
release) pattern='^[a-z0-9]+([.-][a-z0-9]+)*$' ;;
*) pattern='^[a-z0-9]+(-[a-z0-9]+)*$' ;;
esac

if ! printf '%s\n' "$slug" | grep -Eq "$pattern"; then
    if [ "$type" = release ]; then
        fail "Release slug '$slug' must be lowercase, like 2.5.0 or 2.5.x-tvos."
    fi
    fail "Slug '$slug' must be lowercase kebab-case: letters and digits, single dashes between words."
fi

if [ "${#branch}" -gt 60 ]; then
    fail "Branch '$branch' is ${#branch} characters. Keep it under 61 so it stays readable in Git UI tools."
fi

if [ -n "$reference" ]; then
    reference=$(printf '%s' "$reference" | tr '[:lower:]' '[:upper:]')
    if ! printf '%s\n' "$reference" | grep -Eq '^[A-Z0-9]{2,12}$'; then
        fail "Reference '$reference' must be 2-12 letters or digits."
    fi
    lower_reference=$(printf '%s' "$reference" | tr '[:upper:]' '[:lower:]')
    case "$slug" in
    "$lower_reference"-*) ;;
    *) fail "Branch name must include its reference: $type/$lower_reference-<slug>." ;;
    esac
    if [ -z "$record" ]; then
        case "$reference" in
        *[A-Z]*)
            fail "A diagnostics reference needs --record with the tracked document that holds the findings."
            ;;
        esac
    fi
fi

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

if git show-ref --verify --quiet "refs/heads/$branch"; then
    fail "Branch '$branch' already exists. Switch to its worktree or pick another name."
fi

if [ -z "$base" ]; then
    if git rev-parse --verify --quiet 'refs/remotes/github/main^{commit}' >/dev/null; then
        base=github/main
    else
        base=main
    fi
fi

if ! git rev-parse --verify --quiet "$base^{commit}" >/dev/null; then
    fail "Base '$base' is not a commit. Fetch it first or pass another base."
fi

main=$(git worktree list --porcelain | sed -n '1s/^worktree //p')
if [ -d "$HOME/Sources/Worktrees" ]; then
    parent="$HOME/Sources/Worktrees"
else
    parent=$(dirname "$main")
fi
dir="$parent/$(basename "$main")-${branch//\//-}"

if [ -e "$dir" ]; then
    fail "$dir already exists."
fi

if ! git worktree add --no-track "$dir" -b "$branch" "$base"; then
    fail "Could not create the worktree for '$branch'."
fi

metadata=(python3 "$root/Scripts/manage-branch.py" --root "$dir" set "$branch" --base "$base" --replace)
[ -z "$reference" ] || metadata+=(--reference "$reference")
[ -z "$record" ] || metadata+=(--record "$record")
[ -z "$bundle" ] || metadata+=(--bundle "$bundle")

if ! "${metadata[@]}"; then
    git -C "$root" worktree remove "$dir" >/dev/null 2>&1 || true
    git -C "$root" branch -D "$branch" >/dev/null 2>&1 || true
    fail "Couldn't write metadata for '$branch'; removed the new worktree and branch."
fi

echo "Branch '$branch' from $base in $dir"
if [ -n "$reference" ]; then
    echo "  Reference: $reference"
fi
if [ -n "$record" ]; then
    echo "  Record: $record"
fi
echo "  cd \"$dir\""
