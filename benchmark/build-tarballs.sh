#!/bin/bash
# Builds the clean Mendel task tarballs that a sandbox run unpacks
# (run-worker.sh with MENDEL_TARBALL, PLAN.md "Sandbox runs from a
# tarball"). Each tarball holds one directory, `mendel/`: a plain git repo
# with the full history of one bench base and nothing else. `master` points
# at the base, so every commit hash matches this repository and scoring
# against the base still works. No other branch, tag, remote, stash, reflog,
# hook, note, or dependency is inside. The work tree is checked out; the index
# carries no stat data, so git re-reads each file once on the first
# `git status` after unpack.
#
# The bases are pinned here by full hash, never read from the moving bench
# tags, so a tarball name and its content always match. A new base gets a
# new line in `targets` below, never an edit of an old line. The script reads
# no prompt and no harness file, so a harness change does not change it or
# its output.
#
# What it changes on the machine: it writes `<name>.tar.zst` and
# `<name>.tar.zst.sha256` into the output directory and replaces a previous
# build of the same name. It reads the source repository and writes nothing
# to it. To reverse: delete the output files.
#
# Reproducibility: the same git, tar, and zstd versions give byte-identical
# tarballs (checked by building twice). Another git version can pack the
# objects differently; another zstd version can compress differently. The
# repository content and every commit hash stay the same in all cases. The
# script prints a line when a rebuild differs from the checksum it replaces.
#
# Usage: ./build-tarballs.sh [blind|guided ...]   (no argument builds both)
#
# Environment:
#   MENDEL_REPO          source repository. Default: the repository this kit
#                        is a worktree of.
#   MENDEL_TARBALLS_DIR  output directory. Default:
#                        $XDG_DATA_HOME/choose-a-local-llm/mendel-tarballs
#                        (~/.local/share/... when XDG_DATA_HOME is unset).
set -euo pipefail

targets=(
    "blind v1.2 5bc3d92151b171a493beea060d3f8c62f768369e"
    "guided v3.1 470429fc3c6c0b839ce08a6b9d1f5d625790decd"
)
BENCH_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="${MENDEL_REPO:-$(git -C "$BENCH_DIR" rev-parse --path-format=absolute --git-common-dir)}"
OUT="${MENDEL_TARBALLS_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/choose-a-local-llm/mendel-tarballs}"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null LC_ALL=C TZ=UTC
umask 022
mkdir -p "$OUT"
wanted=("$@")
[ ${#wanted[@]} -gt 0 ] || wanted=(blind guided)
stage=""
trap '[ -z "$stage" ] || rm -rf "$stage"' EXIT

build() {
    local bench="$1" version="$2" sha="$3"
    local name="mendel-$bench-$version-${sha:0:8}.tar.zst"
    stage="$(mktemp -d "$OUT/.build-$bench.XXXXXX")"
    local r="$stage/mendel"
    git init -q --template= -b master "$r"
    git -C "$r" -c core.logAllRefUpdates=false fetch -q --no-tags --update-head-ok \
        --upload-pack="git -c uploadpack.allowAnySHA1InWant=true upload-pack" \
        "$REPO" "$sha:refs/heads/master"
    git -C "$r" -c pack.threads=1 -c repack.writeBitmaps=false repack -a -d -f -n -q
    rm -rf "$r/.git/FETCH_HEAD" "$r/.git/logs" "$r/.git/info" "$r/.git/objects/info/commit-graphs"
    printf '[core]\n\trepositoryformatversion = 0\n\tfilemode = true\n\tbare = false\n\tlogallrefupdates = true\n' > "$r/.git/config"
    GIT_INDEX_FILE="$stage/checkout-index" git -C "$r" read-tree master
    GIT_INDEX_FILE="$stage/checkout-index" git -C "$r" checkout-index -a -f
    rm -f "$stage/checkout-index"
    git -C "$r" read-tree master

    local head refs status count
    head="$(git -C "$r" rev-parse master)"
    refs="$(git -C "$r" for-each-ref --format='%(refname)')"
    status="$(GIT_OPTIONAL_LOCKS=0 git -C "$r" status --porcelain)"
    count="$(git -C "$r" rev-list --count master)"
    git -C "$r" fsck --full --no-dangling --no-progress
    if [ "$head" != "$sha" ] || [ "$refs" != "refs/heads/master" ] || [ -n "$status" ] \
        || [ "$count" != "$(git -C "$REPO" rev-list --count "$sha")" ] \
        || [ -n "$(git -C "$r" config --get-regexp '^remote\.' || true)" ] \
        || [ -e "$r/.git/hooks" ] || [ -e "$r/node_modules" ]; then
        echo "abort: $name: repo check failed (master=$head refs=[$refs] commits=$count status=[$status])" >&2
        exit 1
    fi

    local mtime
    mtime="$(git -C "$r" log -1 --format=%ct master)"
    tar --sort=name --format=gnu --owner=0 --group=0 --numeric-owner \
        --mtime="@$mtime" -C "$stage" -cf - mendel \
        | zstd -q -19 -T1 > "$stage/$name"
    local old=""
    [ -e "$OUT/$name.sha256" ] && old="$(cut -d' ' -f1 "$OUT/$name.sha256")"
    mv "$stage/$name" "$OUT/$name"
    (cd "$OUT" && sha256sum "$name" > "$name.sha256")
    local new size
    new="$(cut -d' ' -f1 "$OUT/$name.sha256")"
    size="$(stat -c %s "$OUT/$name")"
    echo "built $OUT/$name sha256=$new bytes=$size master=$sha commits=$count"
    if [ -n "$old" ] && [ "$old" != "$new" ]; then
        echo "changed $name: previous sha256=$old (git, tar, or zstd version differs?)"
    fi
    rm -rf "$stage"
    stage=""
}

for w in "${wanted[@]}"; do
    found=""
    for t in "${targets[@]}"; do
        read -r bench version sha <<< "$t"
        if [ "$bench" = "$w" ]; then
            build "$bench" "$version" "$sha"
            found=1
        fi
    done
    if [ -z "$found" ]; then
        echo "abort: unknown bench $w (known: blind guided)" >&2
        exit 1
    fi
done
