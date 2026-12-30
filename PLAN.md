# Checkmate plan (solo)

Goal: ship a reusable Chainguard Check for **Track 02 (Rook), "Keep Your Agent in Check"** — the CI Gate Integrity Guard described in `README.md`. One deliverable: copy the `.chainguard/` folder into any repo and it works.

## Status

- [x] Registered on WeMakeDevs (Chainguard onboarding shown as done on the event page)
- [x] Concept locked: static diff-based guard, two rule families (test integrity + CI weakening), zero network, git+bash only. No autonomous agent, no deleted-test-only detector.
- [x] Scaffold built in this repo: `.chainguard/ci/gate-integrity.yaml`, demo app (`src/cart.py`), tests, local test harness (`scripts/run-local-tests.sh`)
- [x] Guard script passes the local test harness (34 scenarios, 0 failed)
- [x] `chainctl checks validate .` passes (chainctl 0.2.435) — root, fresh `.chainguard/`-only copy, and single-file layout all validate. Trap found: validator caps `description:` at 1024 characters
- [x] Demo branch `demo/cheating-agent-fix` (off this `main`): commit 1 red (`3c405d2`, deleted test + `continue-on-error: true` on the workflow test step; guard exits 1), commit 2 green (`c5be6c9`, test restored, masking removed, discount implemented; guard exits 0, pytest 3/3); guard script byte-identical between them (extracted-script md5 `d3b25d4facf70cbe5f2c8877e69d79f6`) and `.chainguard/` diff between the two commits is empty.
- [x] External scorecard reviews (ChatGPT 79/100, Gemini 72/100) and fixes applied: advisory downgrades matched per check name (was a global count heuristic), `test-emptied` now also catches blank/comment-only files, README quick-install and fresh-repo commands added **Publish note:** push this `main` (buggy base) and the demo branch as-is — do NOT fast-forward merge the demo branch into `main` before pushing, or the best-save PR would be empty
- [x] Copy `.chainguard/` into a fresh throwaway repo and verify it still validates and behaves (this is what judges do with finalists) — both layouts validated with chainctl
- [x] Push to a public GitHub repo, connect Chainguard Checks (`chainctl develop init`), open the demo as a real PR and confirm the red/green "best save" on GitHub — done: https://github.com/DhanushPillay/greenwash (org `greenwash`), PR #1 shows Chainguard presubmit fail on the cheat commit and pass on the fix; the demo workflow installs pytest so the Actions test step genuinely runs
- [ ] Record the ≤3 minute demo video
- [ ] Submit before Jan 31, midnight IST (submit hours early, not at the deadline)

## Timeline

### Pre-work (now → Jan 27)
- Finish the checklist items above that don't need the hackathon window.
- Install Chainguard locally (`scoop install main/chainctl` on Windows).
- Watch the workshops: Jan 14, 18:00 GMT and the Jan 25, 16:00 GMT livestream (Erika Heidi, Chainguard).

### Jan 28 — hacking opens (midnight IST)
- Confirm the repo is connected and the Check runs on a pull request.
- Fix anything the first real run surfaces. No new features.

### Jan 29
- Fresh-repo portability pass: Python, JS, Go-flavoured, and no-tests repos.
- Finalize the demo branch history.

### Jan 30
- Freeze code. README already written; check the quickstart commands actually work as written.

### Jan 31
- Record demo: bug (0:25) → catch (1:05) → fix + pass (1:50) → copy into a fresh repo (2:25) → close (2:50).
- Submit early in the day.

## Rules recap (scope cut, on purpose)

Ship: deleted/emptied tests, new skip markers in test files, advisory downgrades (`false`→`true`, plus implicit downgrades — absent advisory means blocking; brand-new advisory checks only warn), `continue-on-error: true` on gate steps/jobs, `|| true` failure masking, guard self-modification, allowlist modification, deleted CI config, `--deselect` additions and test-path `--ignore` in runner configs. Opt-outs: per-line `gate-guard: allow`; per-path globs in `.chainguard/ci/gate-integrity.allow` read from the base revision only (never covers guard/allowlist tampering).

Postponed (do not build unless everything above is done and green): broad suppression comments (`# noqa`, `//nolint`, `@ts-ignore`), `.trivyignore`/`.gitleaksignore` handling, network egress policy diffs, stripped-assertion detection, `xfail`/TODO flagging.

## Traps

- One config layout per repo: `.chainguard/ci.yaml` **or** `.chainguard/ci/*.yaml`, never both. `.yaml`, never `.yml`.
- The primary check must stay blocking (no `advisory: true` in the shipped config).
- Do not modify detection rules between the best-save PR's failing and passing commits.
- No real secrets anywhere in the repo. No network egress in the check.
- GitHub only for the beta; keep PRs far below 3,000 files.
- Deadline is midnight IST Jan 31 — buffer matters more than polish.
