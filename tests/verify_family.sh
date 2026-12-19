#!/usr/bin/env bash
# verify_family.sh - Is this repo's Family/ exactly Buffy's, at the commit family.pin names?
# (docs/FAMILY.md on Buffy, #86.)
#
#   bash tests/verify_family.sh [repo-root]        (default: the current directory)
#
# A standalone (Priestly, Magely, Wildly) carries Buffy's Family/ files unchanged.
# Buffy's Tools/family/export.sh copies them and writes family.pin:
#
#   sha=<40 lowercase hex: a Buffy commit on main>
#   files=Family/Family.lua Family/Druid.lua
#
# This checks the repo's COMMITTED tree (HEAD: family.pin and Family/) against
# Buffy at that sha:
#   * the sha is fetchable, and is an ancestor of Buffy's main (not a topic branch
#     that was closed, or squash-merged with other content);
#   * Family/ holds exactly the pin's files: none missing, none extra;
#   * each one is the same git blob as Buffy's at the sha. Blob ids, not working-tree
#     bytes, because a Windows checkout converts line endings.
#
# Copied from Buffy's Tools/family/verify_family.sh by export.sh, at the pinned sha:
# never edit a consumer's copy. BUFFY_REPO overrides where Buffy is fetched from
# (tests use a local repository). Exits 0 on a match, 1 on a mismatch, 2 on usage.
set -euo pipefail

root="${1:-.}"
repo="${BUFFY_REPO:-https://github.com/Spotnick2/Buffy.git}"
fail() { echo "verify_family: $*" >&2; exit 1; }

[ -d "$root" ] || { echo "usage: bash verify_family.sh [repo-root]" >&2; exit 2; }
# The pin comes from HEAD too, as Family/ does: a pin fixed but not committed must
# not make a commit pass here that fails in CI.
pin=$(git -C "$root" show HEAD:family.pin 2>/dev/null) || fail "no family.pin committed in $root"

# The same reading rule as tests/kit.pin: a trailing " # comment" is dropped,
# the LAST line of a key counts.
value() {
    printf '%s\n' "$pin" | sed -e 's/[[:space:]]\{1,\}#.*$//' | tr -d '\r' \
        | sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" | tail -n 1
}
sha=$(value sha | sed -e 's/[[:space:]]*$//')
files=$(value files)
printf '%s' "$sha" | grep -Eq '^[0-9a-f]{40}$' || fail "family.pin: sha= is not 40 lowercase hex"
[ -n "$files" ] || fail "family.pin: files= is empty"
for f in $files; do
    case "$f" in
        Family/*.lua) ;;
        *) fail "family.pin: $f is not a Family/*.lua path" ;;
    esac
    case "$f" in *..*|*//*) fail "family.pin: $f is not a plain path" ;; esac
done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git init -q "$tmp"
# Trees only (blob:none): ancestry and blob ids need no file contents. A server
# that ignores the filter still works, just fetches more.
git -C "$tmp" fetch -q --filter=blob:none "$repo" "+refs/heads/main:refs/remotes/buffy/main" 2>/dev/null \
    || fail "can't fetch Buffy's main from $repo"
if ! git -C "$tmp" cat-file -e "$sha^{commit}" 2>/dev/null; then
    git -C "$tmp" fetch -q --filter=blob:none "$repo" "$sha" 2>/dev/null \
        || fail "pinned sha $sha can't be fetched from $repo (history rewritten, or no access)"
fi
git -C "$tmp" merge-base --is-ancestor "$sha" refs/remotes/buffy/main \
    || fail "pinned sha $sha is not on Buffy's main"

# What the repo has committed under Family/, as "<path> <blob>".
actual=$(git -C "$root" ls-tree -r HEAD -- Family/ | awk '{ print $4, $3 }' | sort)
expected=""
for f in $files; do
    blob=$(git -C "$tmp" ls-tree "$sha" -- "$f" | awk '{ print $3 }')
    [ -n "$blob" ] || fail "Buffy at $sha has no $f"
    expected="$expected$f $blob"$'\n'
done
expected=$(printf '%s' "$expected" | sort)

if [ "$actual" != "$expected" ]; then
    echo "verify_family: Family/ doesn't match Buffy at $sha" >&2
    diff <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") \
        | sed -n -e 's/^< /  expected: /p' -e 's/^> /  committed: /p' >&2 || true
    echo "  Re-export from Buffy (bash Tools/family/export.sh); never edit Family/ here." >&2
    exit 1
fi
echo "Family/ matches Buffy $sha ($(printf '%s\n' "$expected" | wc -l | tr -d ' ') files)"
