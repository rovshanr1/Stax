#!/usr/bin/env bash
#
# Copies the app part of new commits from `test` to `dev` and leaves the tests behind.
# See "Branches" in CLAUDE.md.
#
#   scripts/port-to-dev.sh --dry-run   show what would be copied
#   scripts/port-to-dev.sh             copy it
#
# The work happens in a temporary worktree. `dev` and `test` move only after every
# check has passed, so a failure leaves both branches as they were. It never pushes.

set -euo pipefail

SHARED=(Stax ARCHITECTURE.md CLAUDE.md README.md .gitignore scripts)
TEST_ONLY='^(StaxTests/|TESTING\.md$)'

fail() { echo "error: $*" >&2; exit 1; }

# The last merge of dev into test after which both had the same shared files.
# Everything before it is already on dev.
find_sync_point() {
    local merge
    for merge in $(git rev-list --first-parent --merges test); do
        if git merge-base --is-ancestor "$merge^2" dev &&
           git diff --quiet "$merge^2" "$merge" -- "${SHARED[@]}"; then
            echo "$merge"
            return
        fi
    done
}

# Moves a branch forward, including the files on disk when it is checked out.
advance() {
    local branch=$1 old=$2 new=$3
    if [ "$(git symbolic-ref --quiet --short HEAD || true)" = "$branch" ]; then
        git merge --quiet --ff-only "$new"
    else
        git update-ref -m "port-to-dev" "refs/heads/$branch" "$new" "$old"
    fi
}

main() {
    local dry_run=false
    case "${1:-}" in
        "") ;;
        --dry-run) dry_run=true ;;
        *) fail "unknown option '$1' (only --dry-run is supported)" ;;
    esac

    cd "$(git rev-parse --show-toplevel)"
    local old_dev old_test sync
    old_dev=$(git rev-parse --verify --quiet refs/heads/dev) || fail "there is no local dev branch"
    old_test=$(git rev-parse --verify --quiet refs/heads/test) || fail "there is no local test branch"

    [ -z "$(git status --porcelain)" ] || fail "commit or stash your changes first"
    git merge-base --is-ancestor dev test ||
        fail "dev has commits that test does not. Run 'git switch test && git merge dev' first"

    sync=$(find_sync_point)
    [ -n "$sync" ] || fail "no merge of dev into test found to start from"

    local commit commits=() others=""
    for commit in $(git rev-list --reverse --topo-order --no-merges "$sync..test" ^dev); do
        others+=$(git diff-tree --no-commit-id --name-only -r "$commit" -- . "${SHARED[@]/#/:(exclude)}" |
            grep -vE "$TEST_ONLY" | sed "s/^/  $(git rev-parse --short "$commit")  /" || true)
        git diff --quiet "$commit^" "$commit" -- "${SHARED[@]}" || commits+=("$commit")
    done

    if [ -n "$others" ]; then
        echo "Not copied, ask the owner how to bring these to dev:"
        echo "$others"
    fi
    if [ ${#commits[@]} -eq 0 ]; then
        echo "Nothing to copy."
        return
    fi

    echo "Commits to copy to dev:"
    for commit in "${commits[@]}"; do git --no-pager show -s --format='  %h  %s' "$commit"; done
    if $dry_run; then return; fi

    WORK=$(mktemp -d)
    trap 'git worktree remove --force "$WORK/tree" 2>/dev/null || true; rmdir "$WORK" 2>/dev/null || true' EXIT
    git worktree add --quiet --detach "$WORK/tree" "$old_dev"

    for commit in "${commits[@]}"; do
        git diff --binary "$commit^" "$commit" -- "${SHARED[@]}" |
            git -C "$WORK/tree" apply --index --whitespace=nowarn ||
            fail "$(git rev-parse --short "$commit") does not apply to dev. Nothing was changed"
        git -C "$WORK/tree" commit --quiet -C "$commit"
    done

    local new_dev new_test
    new_dev=$(git -C "$WORK/tree" rev-parse HEAD)

    git diff --quiet "$new_dev" "$old_test" -- "${SHARED[@]}" ||
        fail "dev would still differ from test in shared files. Nothing was changed"
    if git ls-tree -r --name-only "$new_dev" | grep -qE "$TEST_ONLY"; then
        fail "test files would end up on dev. Nothing was changed"
    fi

    # Merging back records the new sync point for the next run.
    git -C "$WORK/tree" checkout --quiet --detach "$old_test"
    git -C "$WORK/tree" merge --quiet --no-ff -m "Merge branch 'dev' into test" "$new_dev" ||
        fail "dev could not be merged back into test. Nothing was changed"
    new_test=$(git -C "$WORK/tree" rev-parse HEAD)
    git diff --quiet "$old_test" "$new_test" ||
        fail "merging dev back would change test. Nothing was changed"

    advance dev "$old_dev" "$new_dev"
    advance test "$old_test" "$new_test"
    echo "Done: ${#commits[@]} commit(s) copied to dev, and dev merged back into test. Nothing was pushed."
}

main "$@"
