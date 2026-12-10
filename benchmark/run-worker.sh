#!/bin/bash
# Bootstraps one worktree and runs one worker on the issue-13 task.
# Usage: ./run-worker.sh <model> [harness] [bench] [thinking]
#   harness:  pi (the only harness; claude was retired 2026-09-01 — existing
#             claude-code rows stay in the results until replaced)
#   bench:    guided (default) | blind — see PLAN.md; the two tests keep
#             separate prompts, base commits, branch suffixes, and results files.
#   thinking: pi thinking level (off, minimal, low, medium, high, xhigh, max);
#             MANDATORY for pi runs (a level inherited from operator settings is
#             not comparable); appended to the slug so one model can have one
#             row per level.
# Every run gets a pinned environment: a benchmark-owned config dir with the
# frozen agents-global.md as the only global context file, no operator
# extensions/skills/plugins/hooks, and a check that no stray AGENTS.md or
# CLAUDE.md sits in a parent directory of the worktree.
# The pinned config is never a copy of the operator's: it is built fresh by
# ../choose-a-local-llm/tools/gen-pi-models.mjs --run-dir, for the one model
# under test only. The harness values of a run are measurements, never the
# operator's defaults (PLAN.md, and
# ../choose-a-local-llm/docs/methodology/mendel.md "Window and budget"). Pass
# them per run; they land in the pinned config only:
#   MENDEL_WORKTREES_DIR   directory where per-run worktrees are created.
#                          Default: Worktrees row in
#                          ~/.config/choose-a-local-llm/machine.md (+ /mendel),
#                          else $XDG_CACHE_HOME/choose-a-local-llm/worktrees/mendel
#                          (never the repo's parent directory).
#   MENDEL_SITE_ID         the site's pi id to read the row from
#                          (docs/setups/<setup>/models.json), when it differs
#                          from the model argument (for example a run at a
#                          throwaway id like qwen3.8-27b-ista-q8-tb8192).
#                          Default the model argument.
#   MENDEL_CONTEXT_WINDOW  passed as --window to the generator: contextWindow
#                          for this model, from the run's newest creep. Empty
#                          keeps the site row's value.
#   MENDEL_KEEP_RECENT_TOKENS
#                          passed as --keep to the generator: forces
#                          compaction.keepRecentTokens. Empty derives it from
#                          the window curve (docs/methodology/mendel.md,
#                          "Window and budget"): 8192 under 65536, 16384 under
#                          131072, else pi's own default. A small window
#                          cannot hold pi's default keep budget plus a
#                          summary and still do work.
# Sandbox mode (PLAN.md "Sandbox runs from a tarball"): set both variables
# below and the task runs on the sandbox host, from a clean tarball that
# build-tarballs.sh made, instead of a local worktree. The sandbox needs ssh,
# node, pnpm, git, and pi; nothing is installed there. The run branch comes
# back into this repository from a git bundle under the usual branch name, and
# every output lands in the same local files as a local run. Stopping this
# script does not stop the sandbox run; the runner there has its own caps.
#   MENDEL_TARBALL         local path of the bench's tarball
#                          (mendel-<bench>-<version>-<sha>.tar.zst with its
#                          .sha256 beside it). Its master must be the commit
#                          of the bench's base tag.
#   MENDEL_SANDBOX         ssh destination, for example ssh://node@host:2204.
#   MENDEL_SANDBOX_DIR     sandbox directory for attempts, relative to the
#                          sandbox home. Default mendel-bench. The repo goes
#                          to work/<worktree name>, the runner and the pinned
#                          config to harness/<slug>-<bench>; both are removed
#                          after the attempt is back.
#   MENDEL_SANDBOX_MODEL_HOST
#                          host that replaces 127.0.0.1 or localhost in the
#                          pinned config's baseUrl, so the sandbox reaches
#                          the model server. Required when the baseUrl is a
#                          loopback address.
#   MENDEL_SANDBOX_PATH    directories put in front of PATH in the sandbox,
#                          when pi is not on its login PATH.
# auth.json never goes to the sandbox; a provider that needs it cannot run
# there.
# pi runs go through run-pi-rpc.mjs (stateful RPC session with the fixed nudge
# policy, see PLAN.md); never through `pi -p`.
# Blocks until the worker finishes. Spawn several in parallel from separate
# shells; at most one run per plan provider at a time (a plan-provider
# run needs a quiet account — see PLAN.md "Plan accounting").
set -euo pipefail

model="${1:?usage: run-worker.sh <model> [harness] [bench]}"
harness="${2:-pi}"
bench="${3:-guided}"
thinking="${4:-}"
BENCH_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$BENCH_DIR/.." && pwd)"
case "$bench" in
    guided)
        BASE_COMMIT=benchmark-guided-base
        PROMPT="$BENCH_DIR/prompt-guided.txt"
        suffix="-guided-v3.1-issue-13"
        wtprefix="mendel-bench-guided-"
        ;;
    blind)
        BASE_COMMIT=benchmark-blind-base
        PROMPT="$BENCH_DIR/prompt-blind.txt"
        suffix="-blind-v1.2-issue-13"
        wtprefix="mendel-bench-"
        ;;
    *)
        echo "abort: unknown bench $bench" >&2
        exit 1
        ;;
esac
if [ "$harness" = "pi" ] && [ -z "$thinking" ]; then
    echo "abort: pi runs need an explicit thinking level (off|minimal|low|medium|high|xhigh|max)" >&2
    exit 1
fi
# Run evidence lives on the machine, never in a repo scratchpad: a
# scratchpad leaves with its worktree and takes the record with it.
# This path is provisional. The worker is being extracted as its own
# tool; adopt that tool's defaults when it lands and migrate the old
# locations. The override exists so the move is a setting.
RUNS="${MENDEL_RUNS_DIR:-$HOME/.local/share/mendel-benchmark/runs}"
CHOOSE_REPO="${CHOOSE_REPO:-$REPO/../choose-a-local-llm}"
LOOP_CHECK="${LOOP_CHECK:-$CHOOSE_REPO/benchmarks/loop-check.py}"
GEN_PI_MODELS="$CHOOSE_REPO/tools/gen-pi-models.mjs"
if [ ! -e "$GEN_PI_MODELS" ]; then
    echo "abort: no generator at $GEN_PI_MODELS; set CHOOSE_REPO" >&2
    exit 1
fi
slug="$(echo "$model" | tr '/:' '--')"
[ -n "$thinking" ] && slug="${slug}-${thinking}"
branch="${slug}${suffix}"
fslug="${slug}-${bench}"
WORKTREES_DIR="${MENDEL_WORKTREES_DIR:-}"
if [ -z "$WORKTREES_DIR" ]; then
    machine_file="${PREFLIGHT_MACHINE_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/choose-a-local-llm/machine.md}"
    if [ -f "$machine_file" ]; then
        cfg_wt="$(awk '
            /^## / { wanted = (substr($0, 4) == "Ports and paths"); next }
            wanted != 1 { next }
            /^\|/ {
                split($0, cell, "|")
                gsub(/^[ \t`]+|[ \t`]+$/, "", cell[2])
                gsub(/^[ \t`]+|[ \t`]+$/, "", cell[3])
                if (cell[2] == "Worktrees") { print cell[3]; exit }
            }
        ' "$machine_file")"
        [ -n "$cfg_wt" ] && WORKTREES_DIR="${cfg_wt/#\~/$HOME}/mendel"
    fi
fi
WORKTREES_DIR="${WORKTREES_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/choose-a-local-llm/worktrees/mendel}"
mkdir -p "$WORKTREES_DIR"
wt="$WORKTREES_DIR/${wtprefix}${slug}"
sandbox=""
if [ -n "${MENDEL_TARBALL:-}${MENDEL_SANDBOX:-}" ]; then
    sandbox="${MENDEL_SANDBOX:-}"
    if [ -z "$sandbox" ] || [ -z "${MENDEL_TARBALL:-}" ]; then
        echo "abort: sandbox mode needs both MENDEL_TARBALL and MENDEL_SANDBOX" >&2
        exit 1
    fi
    if [ "$harness" != pi ]; then
        echo "abort: sandbox mode runs the pi harness only" >&2
        exit 1
    fi
    tarball="$(cd "$(dirname "$MENDEL_TARBALL")" && pwd)/$(basename "$MENDEL_TARBALL")"
    tarname="$(basename "$tarball")"
    case "$tarname" in
        mendel-"$bench"-*.tar.zst) ;;
        *)
            echo "abort: $tarname is not a $bench tarball (mendel-$bench-<version>-<sha>.tar.zst)" >&2
            exit 1
            ;;
    esac
    if ! (cd "$(dirname "$tarball")" && sha256sum --quiet -c "$tarname.sha256"); then
        echo "abort: $tarname does not match $tarname.sha256; rebuild it with build-tarballs.sh" >&2
        exit 1
    fi
    tar_sha="$(cut -d' ' -f1 "$tarball.sha256")"
    base_sha="$(git -C "$REPO" rev-parse "$BASE_COMMIT^{commit}")"
    tar_master="$(zstd -dc "$tarball" | tar -xO mendel/.git/refs/heads/master)"
    if [ "$tar_master" != "$base_sha" ]; then
        echo "abort: $tarname has master $tar_master, but $BASE_COMMIT is $base_sha" >&2
        exit 1
    fi
    sb_dir="${MENDEL_SANDBOX_DIR:-mendel-bench}"
    sb_path="${MENDEL_SANDBOX_PATH:-}"
    sandbox_branch=issue-13
    git_name="$(git -C "$REPO" config user.name || true)"
    git_email="$(git -C "$REPO" config user.email || true)"
fi
sb() {
    ssh -o BatchMode=yes -o ServerAliveInterval=30 "$sandbox" "${1:-bash -l -s}"
}
sb_vars() {
    declare -p rwt rh sb_path base_sha tar_sha tarname fslug git_name git_email sandbox_branch
    printf '%s\n' 'set -euo pipefail' '[ -z "$sb_path" ] || export PATH="${sb_path//\~/$HOME}:$PATH"'
}
sb_disk() {
    printf '%s\n' 'for d in "$(dirname "$rwt")" "$HOME"; do' \
        '    used="$(df --output=pcent "$d" | tail -1 | tr -dc 0-9)"' \
        '    if [ "$used" -gt 95 ]; then echo "abort: sandbox $d is ${used}% used" >&2; exit 1; fi' \
        'done'
}
if [ -n "$sandbox" ]; then
    bash "$CHOOSE_REPO/tools/preflight.sh" --disk-only "$RUNS"
    rroot="$( { declare -p sb_dir; echo 'cd && mkdir -p "$sb_dir" && cd "$sb_dir" && pwd'; } | sb )"
    rwt="$rroot/work/$(basename "$wt")"
    rh="$rroot/harness/$fslug"
    PI_VERSION="$( { sb_vars; cat <<'EOF'
for d in "$rwt" "$rh"; do
    if [ -e "$d" ]; then
        echo "abort: sandbox $d exists; it is a previous attempt. Move it or use a suffix." >&2
        exit 1
    fi
done
mkdir -p "$(dirname "$rwt")"
dir="$(cd "$(dirname "$rwt")" && pwd)"
while [ "$dir" != "/" ]; do
    for f in AGENTS.md AGENTS.override.md CLAUDE.md; do
        if [ -e "$dir/$f" ]; then
            echo "abort: sandbox $dir/$f would leak into the run" >&2
            exit 1
        fi
    done
    dir="$(dirname "$dir")"
done
for c in node pnpm git tar sha256sum; do
    command -v "$c" > /dev/null || { echo "abort: no $c in the sandbox" >&2; exit 1; }
done
EOF
    sb_disk
    cat <<'EOF'
v="$(pi --version 2> /dev/null || true)"
if [ -z "$v" ]; then
    echo "abort: no pi on the sandbox PATH ($PATH); the owner installs it, or set MENDEL_SANDBOX_PATH" >&2
    exit 1
fi
echo "$v"
EOF
    } | sb )"
else
    bash "$CHOOSE_REPO/tools/preflight.sh" --disk-only "$(dirname "$wt")" "$RUNS"
    PI_VERSION="$(pi --version 2>/dev/null)"
    [ -n "$PI_VERSION" ] || PI_VERSION=unknown
fi
mkdir -p "$RUNS"
echo "$slug: pi $PI_VERSION" >&2

if git -C "$REPO" show-ref --quiet "refs/heads/$branch"; then
    echo "abort: branch $branch exists" >&2
    exit 1
fi

if [ -z "$sandbox" ]; then
    # No stray context files above the worktree: they would layer into the run.
    dir="$(cd "$(dirname "$wt")" && pwd)"
    while [ "$dir" != "/" ]; do
        for f in AGENTS.md AGENTS.override.md CLAUDE.md; do
            if [ -e "$dir/$f" ]; then
                echo "abort: $dir/$f would leak into the run; move it or run from elsewhere" >&2
                exit 1
            fi
        done
        dir="$(dirname "$dir")"
    done

    if [ -e "$wt" ]; then
        echo "abort: $wt already exists; it is a previous run's evidence. Move it or use a suffix." >&2
        exit 1
    fi
    git -C "$REPO" worktree add -b "$branch" "$wt" "$BASE_COMMIT"
    (
        cd "$wt"
        store="$(pnpm store path)"
        [ -n "$store" ]
        bash "$CHOOSE_REPO/tools/preflight.sh" --disk-only "$wt" "$store" "$RUNS"
        pnpm install --frozen-lockfile
        bash "$CHOOSE_REPO/tools/preflight.sh" --disk-only "$wt" "$store" "$RUNS"
    ) > "$RUNS/$fslug-install.log" 2>&1
    echo "$slug: worktree ready at $wt, starting $harness" >&2
fi

# Plan accounting: probe the subscription windows before and after (see PLAN.md).
case "$harness:$model" in
    pi:openai-codex/*|pi:gpt-5.6-*) plan_provider=openai-codex ;;
    pi:xai/*|pi:grok-*) plan_provider=xai ;;
    *) plan_provider=none ;;
esac
if ! node "$BENCH_DIR/probe-plan.mjs" "$plan_provider" --out "$RUNS/$fslug-plan-before.json" > /dev/null; then
    echo "abort: plan probe failed for $plan_provider — no baseline, the run would not be accountable" >&2
    exit 1
fi

# Pinned config dir, one per run, on the machine and never versioned:
# only credentials, model config, and the frozen global instructions get
# in. It is the only record of the sampling the run actually used, so it
# is kept, never deleted.
build_pi_agent_dir() {
    local d="${MENDEL_PI_CONFIG_DIR:-$HOME/.local/share/mendel-benchmark/pi-agent}/$fslug"
    [ -d "$d" ] && mv "$d" "$d-$(date -u +%Y%m%dT%H%M%SZ)"
    mkdir -p "$d"
    local site_id="${MENDEL_SITE_ID:-$model}"
    local gen_args=(--run-dir "$d" --id "$site_id" --as "$model")
    [ -n "${MENDEL_CONTEXT_WINDOW:-}" ] && gen_args+=(--window "$MENDEL_CONTEXT_WINDOW")
    [ -n "${MENDEL_KEEP_RECENT_TOKENS:-}" ] && gen_args+=(--keep "$MENDEL_KEEP_RECENT_TOKENS")
    if ! ( cd "$CHOOSE_REPO" && node tools/gen-pi-models.mjs "${gen_args[@]}" >&2 ); then
        echo "abort: gen-pi-models.mjs failed for $site_id" >&2
        exit 1
    fi
    # auth.json and models-store.json still come from the operator's config:
    # they hold provider credentials and pi's own model-store bookkeeping,
    # neither of which the site data carries.
    for f in auth.json models-store.json; do
        [ -e "$HOME/.pi/agent/$f" ] && cp "$HOME/.pi/agent/$f" "$d/"
    done
    cp "$BENCH_DIR/agents-global.md" "$d/AGENTS.md"
    echo "$d"
}

# Repetition-loop verdict at run close: a flag beside the row, never a stop.
loop_verdict="unchecked"
loop_ratio=""
loop_kind=""
run_loop_check() {
    local log="$RUNS/$fslug-session.jsonl"
    if [ ! -e "$LOOP_CHECK" ]; then
        echo "warning: no loop-check.py at $LOOP_CHECK; set LOOP_CHECK" >&2
        return
    fi
    if [ ! -e "$log" ]; then
        echo "warning: no session log at $log; loop verdict skipped" >&2
        return
    fi
    python3 "$LOOP_CHECK" "$log" > "$RUNS/$fslug-loop.txt" 2>&1 || true
    read -r loop_kind loop_ratio loop_verdict <<< "$(awk '
        /distinct-shape ratio=/ {
            for (i = 1; i <= NF; i++)
                if ($i ~ /^ratio=/) r = substr($i, 7)
            if (best == "" || r + 0 < best + 0) { best = r; k = $1; v = $NF }
        }
        END { if (best != "") print k, best, v }
    ' "$RUNS/$fslug-loop.txt")"
    case "$loop_kind" in
        thinking_delta) loop_kind=thinking ;;
        text_delta) loop_kind=text ;;
        toolcall_delta) loop_kind="tool call" ;;
    esac
    if [ -z "$loop_verdict" ]; then
        loop_verdict="unreadable"
    fi
    echo "$slug: loop verdict $loop_verdict, worst ratio ${loop_ratio:-none} on ${loop_kind:-none}" >&2
}

sandbox_cleanup() {
    { sb_vars; echo 'rm -rf "$rwt" "$rh"'; } | sb
}

# Prints nothing on stdout; its log is the install log of a local run.
sandbox_prepare() {
    { sb_vars; echo 'mkdir -p "$rh/unpack" "$rh/out"'; } | sb \
        && sb "cat > $(printf %q "$rh/$tarname")" < "$tarball" \
        && { sb_vars; cat <<'EOF'
cd "$rh"
echo "$tar_sha  $tarname" | sha256sum -c
node -e 'process.stdin.pipe(require("zlib").createZstdDecompress()).pipe(process.stdout)' < "$tarname" \
    | tar -x -C unpack
mv unpack/mendel "$rwt"
rmdir unpack
rm "$tarname"
cd "$rwt"
if [ "$(git rev-parse master)" != "$base_sha" ] || [ "$(git for-each-ref | wc -l)" != 1 ]; then
    echo "abort: the unpacked repo is not the base $base_sha alone" >&2
    exit 1
fi
if [ -n "$git_email" ] && ! git config --global user.email > /dev/null 2>&1; then
    git config user.name "$git_name"
    git config user.email "$git_email"
fi
EOF
        sb_disk
        echo 'pnpm install --frozen-lockfile'
        sb_disk
    } | sb
}

# The sandbox reaches the model server over the LAN, never on loopback.
sandbox_model_host() {
    python3 - "$1/models.json" "${MENDEL_SANDBOX_MODEL_HOST:-}" <<'PYEOF'
import json
import sys
from urllib.parse import urlsplit

path, host = sys.argv[1], sys.argv[2]
models = json.load(open(path))
for name, provider in models.get('providers', {}).items():
    url = urlsplit(provider.get('baseUrl', ''))
    if url.hostname not in ('127.0.0.1', 'localhost', '::1'):
        continue
    if not host:
        sys.exit(f'abort: provider {name} uses {url.geturl()}; set MENDEL_SANDBOX_MODEL_HOST')
    netloc = host + (f':{url.port}' if url.port else '')
    provider['baseUrl'] = url._replace(netloc=netloc).geturl()
    print(f'{name}: baseUrl {provider["baseUrl"]} in the sandbox', file=sys.stderr)
with open(path, 'w') as f:
    json.dump(models, f, indent=2)
    f.write('\n')
PYEOF
}

# Runs the runner detached in the sandbox, so a dropped ssh connection does not
# end the attempt, and waits for its exit code.
sandbox_run() {
    tar -cf - --exclude=auth.json -C "$agentdir" --transform 's,^\.,agent,' . \
        -C "$BENCH_DIR" run-pi-rpc.mjs -C "$(dirname "$PROMPT")" "$(basename "$PROMPT")" \
        | sb "tar -x -C $(printf %q "$rh")"
    local prompt_name model_arg="$model" thinking_arg="$thinking"
    prompt_name="$(basename "$PROMPT")"
    { sb_vars; declare -p prompt_name model_arg thinking_arg; cat <<'EOF'
cd "$rwt"
git switch -q -c "$sandbox_branch" "$base_sha"
nohup setsid bash -c 'PI_CODING_AGENT_DIR="$1/agent" node "$1/run-pi-rpc.mjs" --model "$2" \
    --prompt "$1/$3" --out "$1/out/$4" --cwd "$5" --thinking "$6" 2> "$1/out/$4-runner.log"
    echo $? > "$1/exit-code"' _ "$rh" "$model_arg" "$prompt_name" "$fslug" "$rwt" "$thinking_arg" \
    > "$rh/launch.log" 2>&1 < /dev/null &
EOF
    } | sb
    echo "$slug: running in the sandbox at $rwt" >&2
    local st
    while :; do
        sleep 30
        if ! st="$(sb "cat $(printf %q "$rh/exit-code") 2> /dev/null || true")"; then
            echo "$slug: sandbox unreachable, still waiting" >&2
            continue
        fi
        [ -z "$st" ] || break
    done
    rc="$st"
}

# Brings back what a local run leaves in the worktree and in $RUNS: the run
# branch, TASKS.md, the uncommitted work, and the runner outputs.
sandbox_collect() {
    local sandbox_tip snapshot
    sandbox_tip="$( { sb_vars; cat <<'EOF'
pkill -f "$rwt" 2> /dev/null || true
cd "$rwt"
if [[ -f TASKS.md && ! -L TASKS.md ]]; then
    cp TASKS.md "$rh/TASKS.md"
fi
git add --all --intent-to-add
git diff HEAD --binary > "$rh/out/$fslug-uncommitted.patch"
[ -s "$rh/out/$fslug-uncommitted.patch" ] || rm -f "$rh/out/$fslug-uncommitted.patch"
sandbox_ref="refs/heads/$sandbox_branch"
if [ "$(git symbolic-ref -q HEAD || true)" != "$sandbox_ref" ]; then
    echo "warning: HEAD is not $sandbox_branch in the sandbox; only $sandbox_branch comes back" >&2
fi
if [ "$(git rev-list --count "$base_sha..$sandbox_ref")" != 0 ]; then
    git bundle create -q "$rh/out/$fslug-attempt.bundle" "$base_sha..$sandbox_ref"
fi
git rev-parse --verify "$sandbox_ref"
EOF
    } | sb )" || return 1
    rm -f "$RUNS/$fslug-attempt.bundle" "$RUNS/$fslug-uncommitted.patch"
    sb "cd $(printf %q "$rh/out") && tar -cf - *" | tar -x -C "$RUNS" || return 1
    sb "tar -C $(printf %q "$rh/agent") -cf - ." | tar -x -C "$agentdir" || return 1
    if sb "test -f $(printf %q "$rh/TASKS.md")"; then
        snapshot="$RUNS/$fslug-TASKS.md"
        if ! (umask 077; set -o noclobber; sb "cat $(printf %q "$rh/TASKS.md")" > "$snapshot"); then
            echo "warning: could not save $snapshot; preserve TASKS.md from the sandbox" >&2
        fi
    fi
    if [ -e "$RUNS/$fslug-attempt.bundle" ]; then
        git -C "$REPO" bundle verify -q "$RUNS/$fslug-attempt.bundle" || return 1
        git -C "$REPO" fetch -q --no-tags "$RUNS/$fslug-attempt.bundle" "refs/heads/$sandbox_branch:refs/heads/$branch" || return 1
    else
        git -C "$REPO" branch "$branch" "$sandbox_tip" || return 1
    fi
    if [ "$(git -C "$REPO" rev-parse "refs/heads/$branch")" != "$sandbox_tip" ]; then
        echo "abort: branch $branch does not match sandbox branch $sandbox_branch at $sandbox_tip" >&2
        return 1
    fi
    echo "$slug: branch $branch at $sandbox_tip, back from the sandbox" >&2
}

if [ -n "$sandbox" ]; then
    agentdir="$(build_pi_agent_dir)"
    sandbox_model_host "$agentdir"
    if ! sandbox_prepare > "$RUNS/$fslug-install.log" 2>&1; then
        sandbox_cleanup
        echo "abort: sandbox preparation failed; see $RUNS/$fslug-install.log" >&2
        exit 1
    fi
    echo "$slug: sandbox repo ready at $rwt, starting $harness" >&2
    start=$(date -u +%FT%TZ)
    sandbox_run
    end=$(date -u +%FT%TZ)
    if ! sandbox_collect; then
        echo "abort: collection failed; the attempt stays in the sandbox at $rwt and $rh" >&2
        exit 1
    fi
    sandbox_cleanup
    if [ "$rc" != 0 ]; then
        echo "abort: the runner exited $rc in the sandbox; its outputs and the branch are back" >&2
        exit "$rc"
    fi
else
    cd "$wt"
    start=$(date -u +%FT%TZ)
    case "$harness" in
        claude)
            echo "abort: the claude harness is retired (2026-09-01); run models through pi" >&2
            exit 1
            ;;
        pi)
            agentdir="$(build_pi_agent_dir)"
            PI_CODING_AGENT_DIR="$agentdir" \
            node "$BENCH_DIR/run-pi-rpc.mjs" --model "$model" --prompt "$PROMPT" \
                --out "$RUNS/$fslug" --cwd "$wt" --thinking "$thinking" \
                2> "$RUNS/$fslug-runner.log"
            ;;
        *)
            echo "abort: unknown harness $harness" >&2
            exit 1
            ;;
    esac
    end=$(date -u +%FT%TZ)
fi
if [ -e "$RUNS/$fslug-meta.json" ]; then
    PI_VERSION="$PI_VERSION" python3 - "$RUNS/$fslug-meta.json" <<'PYEOF'
import json
import os
import sys

path = sys.argv[1]
meta = json.load(open(path))
meta['pi_version'] = os.environ['PI_VERSION']
json.dump(meta, open(path, 'w'), indent=2)
PYEOF
fi
run_loop_check
node "$BENCH_DIR/probe-plan.mjs" "$plan_provider" --out "$RUNS/$fslug-plan-after.json" > /dev/null \
    || echo "warning: plan probe after the run failed; record the plan share by hand" >&2
if [ -z "$sandbox" ]; then
    pkill -f "$wt" 2>/dev/null || true
    if [[ -f "$wt/TASKS.md" && ! -L "$wt/TASKS.md" ]]; then
        snapshot="$RUNS/$fslug-TASKS.md"
        if ! (umask 077; set -o noclobber; cat "$wt/TASKS.md" > "$snapshot"); then
            echo "warning: could not save $snapshot; preserve TASKS.md from the worktree" >&2
        fi
    fi
    # The model's uncommitted work is evidence too: the worktree is removed later.
    git -C "$wt" add --all --intent-to-add
    git -C "$wt" diff HEAD --binary > "$RUNS/$fslug-uncommitted.patch"
    [ -s "$RUNS/$fslug-uncommitted.patch" ] || rm -f "$RUNS/$fslug-uncommitted.patch"
fi
sandbox_fields=""
[ -z "$sandbox" ] || sandbox_fields=",\"tarball\":\"$tarname\",\"tarball_sha256\":\"$tar_sha\""
printf '{"model":"%s","harness":"%s","bench":"%s","thinking":"%s","plan_provider":"%s","branch":"%s","base_commit":"%s","start":"%s","end":"%s","pinned_env":"agents-global v1.0","loop_flag":"%s","loop_ratio":"%s","loop_kind":"%s"%s}\n' \
    "$model" "$harness" "$bench" "$thinking" "$plan_provider" "$branch" "$(git -C "$REPO" rev-parse --short "$BASE_COMMIT")" "$start" "$end" "$loop_verdict" "$loop_ratio" "$loop_kind" "$sandbox_fields" > "$RUNS/$fslug-worker.json"
echo "$slug: done" >&2
