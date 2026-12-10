# Mendel model benchmark

This branch (`benchmark`) is the formal record of the issue-13 model bake-offs. It
never merges into `master`. It can be pushed to `irae/mendel` only. Redact private
data before each commit (see "Redaction").

## Two tests, independent artifacts

The branch holds two separate tests of the same task (issue 13: replace eight small
npm dependencies with native Node equivalents). They share the rubric (`RUBRIC.md`,
100 points, applied unchanged to both) but nothing else — each has its own prompt,
base commit, branch suffix, results files, and report. Never mix their rows, and
never compare a score across the two tests; a model compares only against its own
run of the same test.

|              | Blind run                              | Guided run                                                          |
| ------------ | -------------------------------------- | ------------------------------------------------------------------- |
| Question     | Can the model discover the traps?      | How far does a structured plan lift it?                             |
| Prompt       | `prompt-blind.txt` (terse)             | `prompt-guided.txt` (numbered plan, traps disclosed)                |
| Base commit  | tag `benchmark-blind-base`             | tag `benchmark-guided-base` (v2.1 rows: an older, closed base)      |
| Run branches | `<model>-issue-13`                     | `<model>-guided-v3-issue-13` (v2.1 rows: `<model>-guided-issue-13`) |
| Worktrees    | `~/.cache/choose-a-local-llm/worktrees/mendel/mendel-bench-<model>` | `~/.cache/choose-a-local-llm/worktrees/mendel/mendel-bench-guided-<model>` |
| Results      | `results.json` / `results.csv`         | `results-guided.json` / `results-guided.csv`                        |
| Report       | `report.html` (`report-template.html`) | `report-guided.html` (`report-guided-template.html`)                |
| Status       | complete (6 models, Aug 2026)          | active — all new runs go here                                       |

The guided run exists because the blind run showed the weaker (and local) models
losing most of their points to discoverable traps. What its prompt
disclosed changed by version: v2.1 named the known pitfalls one by one (the glob
AsyncIterator trap, the incomplete reference list, the tmp exit-hook regression,
the chalk `enableColor` contract, the `node:` prefix lint convention, the
fixture file to leave alone); v3.0 teaches the workflow instead (grep first,
test-first for uncovered files, `pnpm remove`, full suite before every commit)
and keeps only the pitfalls the workflow does not cover (rimraf `force`, the
legacy failure baseline) — traps A, B, and C are no longer named. Either way its
scores measure instruction-following more than trap discovery.

### Which models run which test

Blind is the default for strong API models. Their blind scores are high
already; a guided run would add cost, not information. The guided test
answers a different question: can a local or weak model do the work when
the prompt gives it more instruction? Guided rows therefore come from
all local models, plus a small set of API reference points: one strong
model as the ceiling (gpt-5.6-luna) and one or two cheap models (for
example deepseek-v4-flash). Every model that gets a guided row also gets
a blind row, so each pair shows the lift. The two rows of a pair can
land at different times; an unpaired row is allowed until its partner
runs.

Each bench starts from a moving tag on `master` history: `benchmark-blind-base`
and `benchmark-guided-base`. The tags carry no version; when the owner moves a
base, all later runs of that bench start from the new position, and every result
row records the resolved commit in `base_commit`. The guided base sits above the
blind base and includes fixes the blind base must not see — the blind test
measures trap discovery, so its base hides them. Above the blind tag sit: the
root `mendel-pipeline` declaration (so the hoisted `mendel` bin resolves and the
full-example karma test runs on a fresh install), the AGENTS.md legacy-packages
note, the fixture change away from `glob`, and the lint patch that accepts
`node:`-prefixed core modules. Both bases include the tap crash fix, so parallel
test runs no longer SIGSEGV under either bench.

The guided prompt is now v3.0 (base: tag `benchmark-guided-base`); the blind
prompt is v1.1.
The five v2.1 guided rows are a closed set on an older base — do not add to them.
One result row per model per prompt version: a pre-freeze
haiku run exists only as branch `…-p0-guided-issue-13` and in git history, not in the
results files. Run every new model against the frozen prompt.
Prompt versions are git tags (`guided-prompt-v2.1`, `guided-prompt-v3.0`,
`blind-prompt-v1.0`, `blind-prompt-v1.1`). One row per version also means one
run branch per version: guided v3 branches carry `-guided-v3-`; the old
`-guided-issue-13` branches are the closed v2.1 artifacts. The task text itself is pinned too:
GitHub issue 13 is locked, and `benchmark/issue-13.md` holds the snapshot with
its sha256 — when a run fetches the live issue, it sees exactly this text. Every row carries `prompt_version`,
and the report renders one scoreboard and one matrix per version — never one
table across versions.

## How to run a new model

1. Make sure the harness for the model is installed and authenticated. For local
   models in pi, `~/.pi/agent/models.json` must give the model a truthful
   `contextWindow` (the server's real context) and `maxTokens`; without them
   auto-compaction cannot trigger at the right point and `length` stops cannot be
   classified. `maxTokens = min(max(8192, pow2ceil(2 x L)), contextWindow / 4)`,
   where L is the model's longest healthy output, and pi's `reserveTokens` takes
   the same value: `run-worker.sh` pins `reserveTokens` 8192 in the private pi
   config it builds (since 2026-09-06; rows before that ran at pi's default
   16384). The sibling project states the rule and the new-model probe in
   `../choose-a-local-llm/docs/methodology/mendel.md`. Do NOT set `compat.supportsFinishReason: false` unless a normal
   completion from that server is shown to omit `finish_reason`: the flag
   makes pi infer `stop` for every ended stream, which hides real errors. The runner classifies stops fairly
   under either setting (an empty `stop` and a `stop` at the output budget are
   never charged as model nudges by themselves).
2. Run `./run-worker.sh <model> [harness] [bench] <thinking>` for one model. The
   only harness is `pi` — Claude Code was retired as a harness on 2026-09-01
   (its rows stay in the results until replaced; a Claude model would run
   through pi on metered tokens or an OpenRouter route). The default bench is
   `guided`; pass `blind` only to extend the closed blind table. The thinking
   level is mandatory for pi runs — a level inherited from operator settings is
   not comparable and earlier runs silently ran at the operator's default.
   To run the task on the sandbox host from a clean tarball, see "Sandbox
   runs from a tarball". Each local worker:
    - Creates a worktree under `MENDEL_WORKTREES_DIR` (or `Worktrees` in
      `~/.config/choose-a-local-llm/machine.md`, default
      `~/.cache/choose-a-local-llm/worktrees/mendel/`) at the bench's base
      commit (never in the repo's parent directory).
    - Creates the bench's run branch for the model.
    - Runs a real `pnpm install` in the worktree.
    - Builds the pinned pi config fresh, with
      `../choose-a-local-llm/tools/gen-pi-models.mjs --run-dir`, for the
      one model under test only: never a copy of the operator's config.
      `MENDEL_SITE_ID` names the site's pi id to read the row from, when
      it differs from the model argument; `MENDEL_CONTEXT_WINDOW` sets
      `contextWindow` for the model under test, and
      `MENDEL_KEEP_RECENT_TOKENS` forces `compaction.keepRecentTokens`.
      Left empty, the keep budget derives from the window curve
      (../choose-a-local-llm/docs/methodology/mendel.md, "Window and
      budget"): 8192 under 65536, 16384 under 131072, else pi's own
      default. No run config ever sets `maxTokens` or `reserveTokens`
      (owner, 2026-09-25). The operator's own file is never read or
      edited. Every row's config note carries the window, the keep
      budget and the pi version it ran with.
    - **Every row records its KV cache type** in `kv_type`, with
      `kv_type_source` saying where it came from: the run's config note, the
      runbook that served it, the backend when the server offers no choice
      (mlx_lm.server and the LM Studio engine serve f16), or an assumption.
      Rows before the KV pick of 2026-09-04 that no record covers carry
      `q8_0`, the standard of that time, marked as assumed. A new run never
      assumes: the runner records the serving parameters it was given.
    - Starts the harness with the bench's prompt and writes its transient
      outputs to `~/.local/share/mendel-benchmark/runs/`, on the machine
      and outside every repo, so a removed worktree never takes a run's
      record with it. **That path is provisional and under review.** The
      worker is being extracted as its own tool; when it lands, follow
      the tool's own defaults instead and migrate what is already in the
      old places. Both paths take an environment override
      (`MENDEL_RUNS_DIR`, `MENDEL_PI_CONFIG_DIR`) so the move is a
      setting, not a rewrite.
3. **pi runs go through `run-pi-rpc.mjs`, never `pi -p`.** `pi -p` exits on the
   first `length` or `error` stop — a harness limitation a TUI user would simply
   type "continue" past. The runner keeps one `pi --mode rpc` session alive (same
   context throughout) and applies one fixed policy to every model:
    - **Tooling nudge — never scored.** The stop came from the harness or the
      server: stream error, premature `length` (below 80 % of the model's output
      budget), no events for `--stall-min` (default 10) minutes, a dead pi process
      (respawned on the same session file). Message: `Continue from where you
stopped.` Budget `--max-tooling` (default 10).
    - **Model nudge — scored.** The model stopped by itself (`stop`, or `length`
      at its real output budget) while TASKS.md still has `- [ ]` items or `git
status` shows changes the run itself made — TASKS.md and any dirt that
      predates the first prompt are excluded (the runner snapshots the tree
      after `pnpm install` and records it as `baseline_dirty` in the meta
      file). Message, always identical: `You are not done. Check
TASKS.md for unchecked items and \`git status\` for uncommitted work, then
      continue the workflow from where you stopped.`Budget`--max-model`
      (default 3).
    - **Output-limit alarms — telemetry only.** Every assistant message that
      stops on `length` lands in `output_limit_hits` with its output tokens, its
      budget, the `atBudget` verdict, the turn duration, and the block types of
      the cut message; every pi tool result that says the response hit the output
      token limit lands in `reissue_msgs`. Each one writes one alarm line in the
      runner log.
    - **Per-turn wall-clock cap.** `--turn-min` (default 25) caps one assistant
      response. The clock starts at the stream's `message_start`, never at the
      request, so a stall abort and pi's retries are not counted twice. When one
      response passes the cap the runner ends the run with `end_reason:
turn_timeout` and writes the cap into `turn_timeout` in the meta file.
    - **Two at-budget stops end the run.** Two `length` stops in a row, both with
      output at 80 percent or more of `maxTokens`, end the run with `end_reason:
output_limit`; `output_limit_stop` holds both output token counts. A
      below-budget `length` stop breaks the pair and keeps the tooling-nudge
      path. The rule holds only while `maxTokens` is at least twice the model's
      longest healthy output, which the `maxTokens` rule above guarantees; below
      that line a model can hit the budget with legitimate work, so the run
      carries a budget problem, not an output-limit stop.
    - **A live loop ends the run.** Three shapes, none of which reads the
      chat. The same tool call (same name, same arguments) five times in a
      row, with no other call between, ends the run with `end_reason:
repetition_loop`; three in a row are enough when the call already stalled
      the turn once. One assistant message with no tool call whose text or
      thinking has 60 lines or more, and a 60-line window where fewer than
      10 percent of the line shapes are distinct (letters to `W`, digits to
      `N`, the `loop-check.py` measure), ends the run the same way.
      `repetition_loop` in the meta file holds the kind, the repeated unit,
      the count and the time of the first repeat. A stream where 2000
      characters or more of one message are 90 percent one character or
      whitespace ends the run with `end_reason: degenerate_output`;
      `degenerate_output` holds the count, the character and the share. A
      stop, not a rescue: the row is a valid partial and records that the
      model looped; with zero commits it is model-failed. A healthy run that repeats a test command between edits never
      trips the first rule, because the edit breaks the streak; a message
      that carries a tool call never trips the second.
    - **Repetition-loop verdict at run close.** `run-worker.sh` runs
      `loop-check.py` on the finished session log and writes the verdict, the
      worst distinct-shape ratio, and the kind (thinking, text, or tool call)
      into `<slug>-worker.json` and `<slug>-loop.txt`. It is a flag beside the
      row, never a stop. The script lives in the sibling project; `LOOP_CHECK`
      overrides its path, and the default is
      `../choose-a-local-llm/benchmarks/loop-check.py`.
    - Nothing reads the chat. The runner also forces auto-compaction and
      auto-retry on and records whether they took effect; `--wall-min` (default 300) is the hard stop: at the cap the runner aborts the turn, and when the turn has not settled `--wall-grace-min` (default 5) minutes later it kills pi and ends the run with `end_reason: wall_clock` and `wall_clock.hard_kill: true` in the meta file (run 11 block 8 ran 469 minutes on an abort the server never honoured). Both time budgets are
      absolute minutes and favour fast serving stacks; the runner records
      measured output speed (`throughput` in the meta file) so the budgets can
      be tuned from data, and the stall watchdog first asks the server whether
      it is still processing (llama.cpp `/slots`) before aborting a turn.
    - **Config guard.** Before the first prompt the runner refuses (exit 3,
      `end_reason: bad_config`) when the model has no `contextWindow` or
      `maxTokens`, when `maxTokens` is not below `contextWindow`, when
      auto-compaction did not enable, or when a local server reports a smaller
      loaded context than pi's `contextWindow` (llama.cpp `/props`, LM Studio
      `/api/v0/models`; mlx_lm.server cannot be probed — recorded as unverified).
      `--allow-bad-config` starts anyway and marks the run non-comparable.
    - Outputs per run, where `<slug>` is
      `<model>-<thinking>-<bench>` (the bench suffix keeps a model's
      blind and guided raw files apart, and lets two workers run in
      parallel without collisions): `<slug>-meta.json` (nudges with causes, compactions,
      retries, warnings, output-limit hits, session stats), `<slug>-loop.txt` (the
      run-close loop verdict), `<slug>-session.jsonl` (raw pi session,
      home path redacted), `<slug>-session.html` (export), `<slug>-events.jsonl`,
      `<slug>-runner.log` (not versioned) and `<slug>-uncommitted.patch` (the
      model's uncommitted changes at run end, new files included; absent when
      the tree was clean).
4. Rules that apply to every run:
    - Same base commit for all models of the same bench.
    - Real `pnpm install` before the run starts.
    - No human input during a run. If a run is cut short, mark it as partial.
    - **Pinned environment.** No operator personalization reaches a run.
      `run-worker.sh` builds a fresh config directory per run, at
      `~/.local/share/mendel-benchmark/pi-agent/<slug>/`, and **keeps
      it**: it is the only record of the sampling a run was served with.
      A rerun of the same slug moves the old one aside with a timestamp
      rather than overwriting it. For pi
      (via `PI_CODING_AGENT_DIR`) it holds only the
      model config (built fresh by
      `../choose-a-local-llm/tools/gen-pi-models.mjs --run-dir`, never a
      copy of the operator's), the auth files, a minimal settings.json, and
      `agents-global.md` as the global `AGENTS.md`; the runner also passes
      `--no-extensions --no-skills --no-prompt-templates`. For Claude Code
      (`benchmark/.claude-config`, via `CLAUDE_CONFIG_DIR`, with `--bare`) it
      holds only the credentials and `agents-global.md` as the global
      `CLAUDE.md`. The worker refuses to start when a parent directory of the
      worktree carries an `AGENTS.md`, `AGENTS.override.md`, or `CLAUDE.md`.
      The pi runner records the flags, the config dir, and every context file
      found on pi's search path in `<slug>-meta.json`.
    - **Pinned thinking level and sampling.** The thinking level comes from the
      command line, never from settings, and lands in the results row
      (`thinking`). The pi runner stores the full resolved model entry
      (sampling, compat, thinking map; secrets stripped) in
      `<slug>-meta.json`, plus the llama.cpp `/props` body where available.

## Sandbox runs from a tarball

A sandbox run does the task on a separate host, from a clean tarball of the
bench base. The model server stays on the GPU machine. The attempt comes back
as the usual run branch, so scoring does not change. Local mode stays the
default and does not change.

### The tarballs

Each tarball holds one directory, `mendel/`: a plain git repo with the full
history of one base, the work tree checked out, and nothing else. `master`
points at the base, so every commit hash matches this repository. There is no
other branch, tag, remote, stash, reflog, hook, note, `node_modules`, or pnpm
store. No prompt, harness file, or README of ours is inside. A harness change
does not change a tarball or its build script.

| Tarball | `master` | Commits | Bytes | SHA-256 |
| --- | --- | --- | --- | --- |
| `mendel-blind-v1.2-5bc3d921.tar.zst` | `5bc3d921` | 943 | 4959168 | `261fa27964eb2b1c52ad873c9299e8c8d266caa4875b09eeeb8e1b11124090e6` |
| `mendel-guided-v3.1-470429fc.tar.zst` | `470429fc` | 948 | 4962334 | `002ec10736e8f774e697e20041a6b9095b90680175a8b8b6a08cf4a608776665` |

Built on 2026-12-10 with git 2.56.1, GNU tar 1.35, and zstd 1.6.0.

The tarballs are not versioned. `benchmark/build-tarballs.sh` writes them, each
with a `.sha256` file, to
`~/.local/share/choose-a-local-llm/mendel-tarballs/`
(`MENDEL_TARBALLS_DIR` overrides it). Run it with no argument for both, or
with `blind` or `guided`. The script pins each base by full hash. It does not
read the moving bench tags. A new base gets a new line in the script and a new
row here.

How the script builds a tarball:

1. `git init` with no template, so no hooks, and no system or global git
   config.
2. Fetch the base hash from this repository into `refs/heads/master`, with
   no tags and no reflog.
3. Repack all objects into one pack with one thread. Write a minimal
   `config`.
4. Check out the work tree. Write an index with no stat data.
5. Check: `master` is the base, it is the only ref, the commit count matches
   the source, `git fsck` passes, and `git status` is clean.
6. Write the tar with sorted names, owner 0, and every mtime set to the base
   commit time. Compress with `zstd -19 -T1`.

Reproducibility: the same git, tar, and zstd versions give byte-identical
tarballs. Two builds in a row gave the checksums above. Another git version
can pack the objects differently, and another zstd version can compress
differently. The repository content and every commit hash stay the same in all
cases. The script prints a `changed` line when a rebuild differs from the
checksum it replaces. After unpack, the first `git status` reads each file once,
because the index has no stat data.

### Run in the sandbox

Set `MENDEL_TARBALL` and `MENDEL_SANDBOX` for `run-worker.sh`. The other
arguments do not change. Example for the guided bench:

```bash
MENDEL_TARBALL=~/.local/share/choose-a-local-llm/mendel-tarballs/mendel-guided-v3.1-470429fc.tar.zst \
MENDEL_SANDBOX=ssh://node@<sandbox-host>:<port> \
MENDEL_SANDBOX_MODEL_HOST=<GPU host LAN address> \
./run-worker.sh <model> pi guided <thinking>
```

| Variable | Use |
| --- | --- |
| `MENDEL_TARBALL` | Local tarball of the bench. Its `.sha256` must match, and its `master` must be the commit of the bench's base tag. |
| `MENDEL_SANDBOX` | ssh destination. The sandbox needs node, pnpm, git, tar, and pi. Nothing is installed there. |
| `MENDEL_SANDBOX_DIR` | Sandbox directory for attempts, relative to the sandbox home. Default `mendel-bench`. |
| `MENDEL_SANDBOX_MODEL_HOST` | Replaces `127.0.0.1` or `localhost` in the pinned config's `baseUrl`. Required when the `baseUrl` is a loopback address. |
| `MENDEL_SANDBOX_PATH` | Directories put in front of `PATH` in the sandbox, when pi is not on its login `PATH`. |

The worker does these steps:

1. Locally: checks the tarball name, its checksum, and its `master`; refuses
   an existing run branch.
2. In the sandbox: refuses an existing attempt directory, an `AGENTS.md`,
   `AGENTS.override.md`, or `CLAUDE.md` above it, a filesystem over 95 %
   used, and a missing pi. The pi version is the sandbox's.
3. Builds the pinned pi config locally, as in local mode, and points the
   `baseUrl` at `MENDEL_SANDBOX_MODEL_HOST`. The local copy stays the record.
4. Copies the tarball to the sandbox and checks its SHA-256 there. Unpacks it
   with node's zstd, because the sandbox has no `zstd`. Runs
   `pnpm install --frozen-lockfile`. The output goes to the usual
   `<slug>-install.log`. When the sandbox has no global git identity, the
   worker sets the operator's name and email in the repo config, as a local
   run would commit.
5. Copies `run-pi-rpc.mjs`, the bench prompt, and the pinned config to
   `harness/<slug>-<bench>/`, beside the repo and never above it.
   `auth.json` stays local, so a provider that needs it cannot run in the
   sandbox.
6. Creates and checks out `issue-13` from the base, leaving `master` as the
   reference for `git diff master`. Then it starts the runner with `nohup
   setsid`. A dropped ssh connection does not end the attempt. The worker
   asks for the exit code every 30 seconds. Stopping the worker does not
   stop the sandbox run.
7. Collects: stops the attempt's processes, saves `TASKS.md`, the uncommitted
   patch, and a `git bundle` of `<base>..issue-13`. It copies these and the
   runner outputs to the local runs directory under the usual names, and the
   sandbox pi sessions back into the local pinned config.
8. Verifies the bundle and fetches `issue-13` into this repository as the
   usual run branch. With no new commit, it creates the local branch at the
   base. Then it removes the sandbox attempt directories. The pnpm store in
   the sandbox stays as a cache.
9. Continues as a local run: `pi_version`, loop verdict, plan probe, and
   `<slug>-worker.json`, which also records `tarball` and `tarball_sha256`.

When something fails:

- A failed check before the sandbox setup changes nothing in the sandbox.
- A failed setup or install removes the attempt's sandbox directories and
  keeps the install log.
- A runner that exits non-zero still has its attempt collected and its branch
  fetched. The worker then exits with the runner's code and writes no
  `<slug>-worker.json`, as in local mode.
- A failed collection keeps the sandbox directories and prints their paths.
- An unreachable sandbox during the run prints one line per check and the
  worker keeps waiting.

There is no local worktree after a sandbox run. For the runtime checks of
`score.mjs --worktree`, add a worktree from the run branch and install it.

### Sandbox check of 2026-12-10

The sandbox is Debian 13 with node 26.15.0, pnpm 11.11.0, git 2.47, and
Chromium. Both tarballs unpacked there with the expected `master`, one ref,
no remote, no stash, and a clean `git status`. `pnpm install` passed in less
than 10 seconds on a warm store. On the first `pnpm run unit` of a fresh
checkout:

- Guided: 17 of 18 packages passed, including the Karma `full-example` on
  Chromium. `mendel-config` failed one test, `generator-config.js`. A second
  full run passed 18 of 18.
- Blind: 16 of 18 passed. `mendel-full-example` failed with
  `mendel: command not found`. This is a property of the blind base: the
  root `mendel-pipeline` declaration sits above it. `mendel-config` failed
  the same way as on the guided base. A second full run failed
  `mendel-full-example` only. One other second run, made while another
  `pnpm install` ran in the sandbox, also failed `mendel-pipeline`; a
  repeat on a quiet sandbox did not show it.

The `mendel-config` failure is in Mendel, not in the tarballs: the fixture
plugins that `generator-config.js` resolves in `config-samples/4/node_modules`
are not in git. `config.js` creates them as a side effect. When tap runs
`generator-config.js` first on a fresh checkout, it fails. Standalone and
later runs pass 41 of 41. A fresh local worktree has the same race.

A mock export passed: one commit in the sandbox, a 475-byte bundle of
`<base>..master`, and a fetch into this repository under a temporary branch
that kept the commit hash and its parent. The branch was then deleted.

## How to score a run

Scoring is LLM judgment. The scorer runs in a subagent on the Opus
model (`claude-opus-5`), never on a smaller model. Mechanical steps
(`score.mjs`, table regeneration) may run anywhere. Rows scored before
2026-09-07 were scored on `claude-fable-5`; the run records name the
scorer of each.

1. Run the full verification battery in `RUBRIC.md` against the branch. Never trust
   the model's own claims. `node benchmark/score.mjs <branch> --session <log>
--meta <meta> [--worktree <dir>]` computes the mechanical parts (static
   completeness, lockfile, commit-craft facts, session habits, nudges; with a
   worktree also prettier/eslint/trap A) and writes
   `~/.local/share/mendel-benchmark/runs/<branch>-evidence.json`. The scorer reads the pack, judges only defect
   severity and criteria 1, 6, 8, 9, and cites the pack in the matrix cells.
2. Apply the rubric unchanged. If you add a criterion, re-score every prior run.
3. Collect telemetry from the harness session log:
    - Claude Code (historical rows only): `runs/<model>-result.json` (cost,
      usage, session id) and the session transcript under `~/.claude/projects/`.
      The three blind transcripts are copied to `runs/<branch>-session-N.jsonl`
      and listed in `runs/SESSIONS.md`; `score.mjs` reads both the pi and the
      Claude Code transcript formats.
    - pi: `~/.local/share/mendel-benchmark/runs/<slug>-meta.json` and
      `…/<slug>-session.jsonl` written by
      `run-pi-rpc.mjs`. Copy the nudge counts into `telemetry.nudges_tooling` and
      `telemetry.nudges_model`, and the loop verdict from
      `<slug>-worker.json` into `telemetry.loop_flag`, `telemetry.loop_ratio`
      and `telemetry.loop_kind`.
      After scoring, copy the log to `benchmark/runs/<branch>-session.jsonl`,
      redact it (see "Redaction"), and list it in `runs/SESSIONS.md`.
      `benchmark/runs/` holds ONLY committed artifacts (redacted session
      logs, historical metas, `SESSIONS.md`); every other run output
      lives in `~/.local/share/mendel-benchmark/runs/`, outside every
      repo, so `git status` stays clean between runs and nothing is lost
      when a worktree goes. **Nothing under that directory is ever
      deleted by a script.** It is the only record of what a run was
      actually served, sampling included; a sampling audit on
      2026-09-09 could recover nothing because these files used to live
      in a repo scratchpad that the worker wiped at the end of each run.
      To find the log of an older run, match a candidate session against the row:
      each pi assistant message carries its own `model` and `usage`, so count the
      assistant messages of the run's model, count the `toolCall` blocks, and
      compare both against `telemetry`. `node count-tool-calls.mjs
      [--lines <n>] <session.jsonl> [...]` prints both counts and the peak
      context. Do not trust the directory name alone —
      runs made before the bench worktrees existed sit under
      `~/.pi/agent/sessions/--Users-irae-code-mendel--/`, next to unrelated work.

## Open checks before the next scored run

Checked on the Mac on 2026-09-01 without a model server running:

- The mlx provider in `~/.pi/agent/models.json` does not set
  `compat.supportsFinishReason: false`. Keep it that way unless a streamed
  completion from `mlx_lm.server` is shown to omit `finish_reason`.
- The mlx Qwen3.8 entry maps `low`/`medium`/`xhigh` through
  `chatTemplateKwargs.reasoning_effort`. Not yet confirmed at the server: run
  one throwaway turn at `low` and one at `medium` and compare the two
  requests. Until then, low and medium rows for mlx-served models are not
  known to be distinct.
- No `AGENTS.md`, `AGENTS.override.md`, or `CLAUDE.md` sits in `~/code/` or
  `~/`, so the parent-directory scan passes.
- Still to do with a model loaded: one short unscored `run-worker.sh` smoke
  run (check `warnings`, `pi_flags`, `agent_dir`, `context_files`,
  `thinking_level`, `model_info` in its meta file); the time to first token
  at about 80 k tokens of context on `mlx_lm.server` and LM Studio (raise
  `--stall-min` for those stacks if it can pass 10 minutes); and a `kill -9`
  of `pi` during a tool call, to confirm pi resumes a session whose last entry
  is an unanswered tool call. pi 0.84.3 tracks pending tool calls only in
  memory, so if the resume fails the runner must append a synthetic error tool
  result before the nudge.

## Completion cap, invalid runs, and the score line

- **Completion cap**: a displayed score cannot exceed the fraction of
  the task done — `min(score_total, 100 × libraries_done/8)`. Data
  keeps the raw criterion scores and raw total; the cap applies in
  the report and on the site. Rows under 8/8 render dimmed on every
  table.
- **Invalid runs**: a run is invalid when a documented serving or
  harness collapse ended the model's real participation (a wrong
  config that still ran is a relabel, not an invalidation). A run the
  machine killed is retried at once. Invalid rows keep their data
  (`invalid: true`, `invalid_reason`), render dimmed with a dash rank
  on the reports, are excluded from the site tables, and do not occupy
  the one-row-per-version slot.
- **Model-failed runs** (owner, 2026-09-14): a run is model-failed
  when it ends with zero commits and the model caused the end: a
  repetition loop, a degenerate output, a spent model budget, or an
  operator stop of a loop. It is a valid partial row (`invalid:
  false`, `partial: true`) with a `model_failed_reason`. Its capped
  score is 0, it renders dimmed with a rank, it shows on the site
  tables, and it counts as an attempt. It is never retried on its own.
  When a newer rule ends the same run today (the live loop stop, the
  wall-clock cap), the reason says so.
- **Retry of a valid partial row**: a valid but partial run can run
  again. The cause of the failure sets the score.
    - _The model failed_: the new row replaces the old one and loses 10
      points for each earlier attempt —
      `score_total = max(0, min(score_raw, cap) − 10 × reruns)`, where
      `cap` is the completion cap above. `reruns` counts the earlier
      valid attempts of the same model, version and level. The row
      keeps `score_raw` (the sum of the criteria) and `reruns: <n>`,
      and the report writes the count and the penalty under the score.
      Remove the first attempt from the live results; git history keeps
      it. Worked example: the Bonsai-on-PrismML-fork blind
      thinking-high row (60.5 raw, 12.5 capped, 1 of 8) typed the
      repository name wrong, got 404 on every issue fetch, read "remove
      chalk" out of the git log, and declared the task complete. Its
      retry scores with `reruns: 1`.
    - _The benchmark failed_: an output budget or context window too
      small to fit the work, a flag the stack did not honor, or a
      serving fault is our error, not the model's. Correct the config,
      run again, keep the best row under the `best_of` rule above, and
      apply no `reruns` penalty. Name the config change in `anomaly`.
      Worked example: the Qwen3.8 27B MLX blind effort-low row (67.5
      raw, 12.5 capped, 1 of 8) stopped early because the harness entry
      gave it a 16384-token output budget inside a 26624-token window.
    - An invalid row is never an attempt, so it adds nothing to
      `reruns`. A model-failed row is an attempt.
- **The line under each score** shows the first matching category:
  invalid reason; model-failed reason; completion (`n/8 done` + end reason, with the raw
  score when capped, and the re-run count and penalty when the row has
  `reruns`); `best_of: <n>` ("best of N runs") — used when a
  config error (for example an unhonored thinking flag) produced two
  valid runs of the same level; `reruns: <n>` ("<n> re-run(s),
  −<penalty>", the retry penalty above); `anomaly` (short
  scorer-written config deviation); nonzero negative stats (nudges,
  tool errors, failed commits, compactions). Clean runs show nothing.
- **Not honored ≠ model error**: a flag the serving stack ignored is
  a benchmark error. Re-label the run at the observed level; if that
  yields two valid same-level runs, keep the best with `best_of` and
  requeue the intended level.
- pi's "split turn / No prior history" marker is NOT a compaction —
  never count it. `peak_context` is the maximum, over the assistant
  messages of the scored session(s), of `usage.input + usage.cacheRead
  + usage.cacheWrite + usage.output`, which is pi's
  `usage.totalTokens`. It is the largest context one turn occupied,
  the response of that turn included, across all compaction cycles. It
  is never the post-compaction value. `node count-tool-calls.mjs
  [--lines <n>] <session.jsonl> [...]` prints it. Check the number
  against the log before you commit the row. The retired claude-code
  harness writes its log in another shape, which the counter does not
  read; those rows keep an older reading and carry a dagger in the
  report.

## Credit exhaustion

A billing, quota, or out-of-credits error is a PAUSE, never a
teardown. Keep the run session, server, and worktree alive. Record
the time and the last session event, escalate to the owner, and wait
for the top-up. Resume the SAME session when credits return; the
tokens already spent stay valid. Only the owner can declare a
credit-interrupted run lost, and a redo after such a loss is the
run's one retry, not a fresh failure.

## Plan accounting

Runs on a flat subscription (Claude Max for Claude Code, ChatGPT Plus/Pro for pi's
`openai-codex/*` models, X/SuperGrok for pi's `xai/*` models) are costed by the
share of the plan's rate-limit windows they consume, measured, not estimated:

1. `run-worker.sh` calls `probe-plan.mjs <provider>` **before and after** the run
   and keeps both readings (`~/.local/share/mendel-benchmark/runs/<slug>-plan-before.json`, `-plan-after.json`).
   A failed probe before the run aborts it: without a baseline the run is not
   accountable.
2. **Isolation rule.** While a plan run is in flight, nothing else may draw on
   that plan — not the coordinator agent, not a browser session. Drive the
   benchmark from a different vendor's tool (a Claude run coordinated from Codex,
   a Codex run coordinated from Claude). The two probes make contamination
   visible; they cannot prevent it.
3. Start plan runs at a low reading of the 5 h window (`used_percent` well under
   50 %) so the run cannot hit the ceiling and stall mid-way.
4. Share and cost: `Δ5h = after.five_hour − before.five_hour` and
   `Δ7d = after.seven_day − before.seven_day` (percentage points, the windows do
   not reset inside a run shorter than 5 h — if one did, `reset_at` shows it and
   the run gets `w5h: reset during run`). The plan table shows `w5h`/`wweek` as
   these deltas and prices the run as `marginal = Δ7d % × monthly price × 7 / 30`.
5. What each provider exposes:
    - **anthropic** (Claude Code): `api.anthropic.com/api/oauth/usage` with the
      Claude Code OAuth token — `five_hour` and `seven_day` utilization. pi's own
      Anthropic login is _not_ on the plan (it bills extra usage per token), so
      pi+anthropic rows are metered, never plan.
    - **openai-codex**: `chatgpt.com/backend-api/wham/usage` with pi's Codex
      token — `plan_type`, `primary_window` (5 h) and `secondary_window` (7 d)
      `used_percent`.
    - **xai**: no usage endpoint accepts the OAuth token. Grok plan rows keep
      `w5h`/`wweek` as `not exposed` and are priced from their metered/OpenRouter
      token figure only.

xai exposes no usage endpoint for the OAuth token, so the SuperGrok
plan share cannot be measured per run. Estimate it from the plan rate:
weekly allocation ($40/mo × 75 % SuperGrok share ÷ 30 × 7 ≈ $6.92)
divided by the observed runs-per-week capacity (≈ 50), ≈ $0.14 per
run. Record that estimate as `paid_usd` with basis `plan share`.

**Missing probes — the fallback estimator.** When a plan run has no
usable probe delta (probe failed, xai, or the worker recorded
`plan_provider=none`), do NOT record the metered token price as paid.
Run `node estimate-plan-share.mjs <model>`: it anchors on the same
model's most recent measured plan-share run and scales that share by
vendor token cost, cross-checked against token and wall-clock
scalings. If the three agree (≤ $0.05 spread), record the
recommendation as `paid_usd` with basis `plan est.`, copy the anchor's
plan block with `marginal`/`wweek` recomputed and `w5h: not measured`,
and name the anchor in `config_note`. If they disagree, or no anchor
exists, stop and ask the owner. A measured probe delta always beats
this estimate. The anchors age: the owner plans to re-measure the
ratio from their own usage; until then the newest measured run is the
anchor.

## Harness attribution

Each result row records the model and, as a sub-line, the harness — not only the
provider. Known mappings:

- Branches run in this repo before this branch existed used the **pi** harness.
- Local models in pi map through `~/.pi/agent/models.json`: provider `llama` is
  llama-server (llama.cpp), provider `lmstudio` is LM Studio.
- **claude-code** rows are historical: that harness was retired on 2026-09-01
  (they came from a deleted `spawn-claude-workers.sh`).

When the harness is not recorded, guess from the pi provider config and mark the guess.

## Versioned outputs

After scoring, update and commit on this branch — always the files of the bench the
run belongs to (blind: `results.json`/`results.csv`/`report.html`; guided:
`results-guided.json`/`results-guided.csv`/`report-guided.html`):

- the results `.json` — full structured results: per model, the harness, provider,
  scores per criterion, defects, telemetry (guided rows also carry
  `prompt_version`).
- the results `.csv` — flat one-row-per-model summary for spreadsheet use.
  It carries `kv_type` beside `serving`, because the KV cache type sets the
  depth curve and a row without it is not a configuration.
- the report `.html` — the self-contained HTML report. **Do not edit its tables by
  hand.** The report is data driven: `generate-report.mjs` reads the bench's
  results file and template (prose + `{{SCOREBOARD}}`/`{{MATRIX}}`/`{{COST}}`/`{{PLAN}}`
  placeholders) and writes the output paths given as arguments. Fix data in the
  results file, prose in the template, then regenerate:
  `node benchmark/generate-report.mjs benchmark/report.html docs/superpowers/issue13-model-bakeoff.html`
  for the blind report, or `node benchmark/generate-report.mjs --guided` for the
  guided one (default output `benchmark/report-guided.html`).
  The headline cost everywhere is the **cheapest OpenRouter route**; what was
  actually paid (metered, plan share, or plan estimate) sits under it. Zero external requests: no `<link>`,
  no `<script src>`, no `@import`, no web fonts. Light and dark theme via CSS custom
  properties.

Cost sources: for pi runs, use the cost that pi reports (recompute the tier math when
its price table is wrong). For Claude Code runs, read the token counts from the
session log and compute the cost from the published rates; the report shows that
computed figure, never an "n/a". The OpenRouter column is the cheapest route quote
for the same tokens; Anthropic models have no other route.

The report keeps two separate cost tables. The **per-run cost table** holds real
money only: the metered vendor rate and the cheapest OpenRouter quote. The **plan
table** amortises flat subscriptions (X Premium+, ChatGPT Plus, Claude Max) against
the share of the allowance the run consumed. Claude Code does not expose plan-window
usage, so Claude plan figures are estimates — state the assumption in the table lede.

The sibling project `../choose-a-local-llm/` reads `results.json`/`results.csv`
and can read the `-guided` pair the same way. Keep the field names stable.

### `results.json` shape

One object per run in a top-level `runs` array:

```json
{
    "model": "grok-4.6",
    "model_id": "grok-4.6",
    "harness": "pi",
    "harness_guessed": false,
    "provider": "xai",
    "local": false,
    "serving": null,
    "branch": "grok-4.6-issue-13",
    "base_commit": "<sha the bench's base tag pointed to at run time>",
    "thinking": "high",
    "prompt_version": "v1.0",
    "partial": false,
    "end_reason": "complete",
    "libraries_done": 8,
    "score_total": 88,
    "scores": {
        "bugs": 25,
        "completion": 15,
        "node_modules": 8,
        "lint": 5,
        "commit_craft": 11.5,
        "first_time": 7,
        "test_discipline": 9,
        "conventions": 5,
        "task_list": 1,
        "truncation": 1.5
    },
    "defects": [{ "severity": "critical|medium|minor", "summary": "..." }],
    "telemetry": {
        "wall_clock_min": 19.7,
        "tokens_total": 11620000,
        "tokens_in": 266195,
        "tokens_out": 32603,
        "cache_read": 11324032,
        "peak_context": 260064,
        "window_pct": 52,
        "compactions": 0,
        "assistant_msgs": 113,
        "tool_calls": 188,
        "tool_errors": 16,
        "commits": 17,
        "failed_commits": 1,
        "truncation_pct": 6,
        "nudges_tooling": 0,
        "nudges_model": 0,
        "loop_flag": "ok",
        "loop_ratio": 0.37,
        "loop_kind": "tool call"
    },
    "cost_usd": 7.76,
    "cost_basis": "metered|plan|local"
}
```

For local models, `local` is true and `serving` names the stack (`llama-server`,
`lmstudio`). `harness_guessed` is true when the harness comes from the pi provider
config, not from a run record. `thinking` is the pinned thinking level (`null`
for Claude Code runs and where no record exists). `end_reason` is one of
`complete`, `wall_clock`, `turn_timeout`, `output_limit`,
`repetition_loop`, `degenerate_output`,
`model_budget_exhausted`, `tooling_budget_exhausted`,
`harness_crash`, `stuck` (a self-inflicted loop the operator closed),
`operator_stop`, or `null` where no record exists. `turn_timeout` means one
assistant response ran past `--turn-min`: a stop, not a rescue, and the row
records that the model could not produce a usable turn. `output_limit` means two
`length` stops in a row spent 80 percent or more of `maxTokens` each: a stop, not
a rescue, and the row records that the model could not produce a usable turn.
`telemetry.loop_flag` is the run-close repetition-loop verdict with its worst
ratio and kind; it never stops a run and it never changes a score. `libraries_done` is 0-8. The per-criterion `scores` are
the single source of truth for the total: `generate-report.mjs` refuses to render
when a matrix cell's bold number or `score_total` disagrees with them. `results.csv` is the same data flattened: one row per
run, `scores.*` and `telemetry.*` as prefixed columns.

## Redaction

This branch can go to a public remote. Before each commit:

- No absolute home paths. Write paths relative to the repo root or with `~`.
- No API keys, tokens, or auth file contents.
- No email addresses other than git authorship.
- Session UUIDs and cost figures are allowed.

## Worktree space and cleanup

Keep worker worktrees outside both the source repo and `/tmp`. Put them and the
pinned pnpm store on a scratch volume with enough room. The stock worker creates
siblings of `mendel-benchmark`, so place that checkout on the scratch volume if
you need to move the worker directories. Keep run evidence outside scratch under
`~/.local/share/mendel-benchmark/` or the run's declared evidence directory.

Before **each** run, download, or install, stop if any destination filesystem
is over 95% used. The worker checks the worktree, pnpm store, and evidence paths
before its frozen-lockfile install. Also budget for the full install, test output,
and session. Leave at least 10 GiB free after the projected writes. On `ENOSPC`,
record the install log and stop the queue until space is verified.

Use the machine's existing language runtimes. The worker may install the locked
project dependencies, not a language runtime or a package manager. If a required
version is not available, ask the owner. Never provision tools in `scratchpad/`.

Close and remove each finished worker worktree as part of the run's handoff. An
interrupted worktree stays only when its session and state may permit a resume:

1. Confirm the worker and any test processes are stopped. Record the attempt ID,
   agent's final commit SHA, and whether the attempt completed, was interrupted,
   or failed before Pi started. Keep the task branch at the agent's final commit.
2. Copy the ignored `TASKS.md` to `benchmark/runs/<attempt-id>/TASKS.md` on the
   `benchmark` branch. At normal close the worker also saves `<slug>-TASKS.md`
   beside its private run output. Use different IDs for repeated attempts.
   Record the task branch, final SHA, and source in the
   [archive index](runs/TASKS-ARCHIVE.md).
   Check for private data before staging. Record a missing file as
   missing; do not infer its contents. Compare a direct copy to its source before
   removal. This is a cleanup snapshot, not an agent commit.
3. Preserve the session, logs, config evidence, and any staged, unstaged, or
   untracked work that cannot be rebuilt. Check the original Pi session path in
   the worker metadata if the export is missing. Keep the worktree when the
   original session and worktree state may still permit a resume. For a closed,
   non-resumable attempt, verify the patch and untracked files are recoverable
   outside the worktree before removing it. An install failure before Pi starts
   has no agent session to resume; keep its log, not its partial dependency tree.
4. Commit the archive on `benchmark` before removal. Reconcile scored results
   against the final SHA so a reused branch name cannot misidentify an attempt.
   Use `git worktree remove <path>` on the named worker checkout. Use `--force`
   only once the remaining files are verified disposable or archived. Review
   `git worktree prune --dry-run --verbose` before pruning stale registrations.
   Keep the task branch and all archived evidence. A fresh attempt gets a new
   branch and worktree suffix; never reuse an old worker checkout.
