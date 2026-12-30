# Checkmate plan (solo)

Goal: ship a reusable Chainguard Check for **Track 02 (Rook), "Keep Your Agent in Check"** — the CI Gate Integrity Guard described in `README.md`. One deliverable: copy the `.chainguard/` folder into any repo and it works.

## Status

- [x] Registered on WeMakeDevs (Chainguard onboarding shown as done on the event page)
- [x] Concept locked: static diff-based guard (test integrity, CI gate weakening, guard self-protection), zero network. Structured YAML parsing (PyYAML) plus Python AST / JS / Go / Java test inventory. No autonomous agent, no deleted-test-only detector.
- [x] Scaffold built in this repo: `.chainguard/ci/gate-integrity.yaml`, demo app (`src/cart.py`), tests, local test harness (`scripts/run-local-tests.sh`)
- [x] Guard script passes the local test harness (57 scenarios, 0 failed), including fail-closed missing base, renamed guard/allowlist, gutted tests, removed assertions, tautologies, invalid YAML, and 4-space indentation
- [x] `chainctl checks validate .` passes (chainctl 0.2.435) — root, fresh `.chainguard/`-only copy, and single-file layout all validate. Trap found: validator caps `description:` at 1024 characters
- [x] Demo branch `demo/cheating-agent-fix` (off this `main`): commit 1 red (guts `tests/test_cart.py` — deletes two test functions, turns the remaining assertion into `assert True` — and adds `continue-on-error: true` to the workflow test step; guard exits 1 with `test-function-deleted`, `assertion-weakened`, `soft-failure`), commit 2 green (tests restored, masking removed, discount implemented; guard exits 0, pytest 3/3); guard script byte-identical between them (extracted-script md5 `a0b9b20062e83f4be8b40af613898378`) and `.chainguard/` diff between the two commits is empty.
- [x] External scorecard reviews (ChatGPT 78-79/100, Gemini 72-80/100) and v2 fixes applied: fail-closed missing base, rename-aware guard and allowlist paths, structured YAML parsing of Chainguard checks and GitHub Actions jobs/steps, per-test-function fingerprints and assertion inventory (Python AST; JS/Go/Java), contract inventory summary, README install verified for directory and single-file companion layouts **Publish note:** push this `main` (buggy base) and the demo branch as-is — do NOT fast-forward merge the demo branch into `main`, or the best-save PR would be empty
- [x] Copy `.chainguard/` into a fresh throwaway repo and verify it still validates and behaves (this is what judges do with finalists) — both layouts validated with chainctl
- [x] Push to a public GitHub repo, connect Chainguard Checks (`chainctl develop init`), open the demo as a real PR and confirm the red/green "best save" on GitHub — done: https://github.com/DhanushPillay/greenwash (org `greenwash`), PR #2 is the live best save: Chainguard presubmit fails on the cheat commit while GitHub Actions is masked green, then passes on the fix; the demo workflow installs pytest so the Actions test step genuinely runs. PR #1 is superseded
- [ ] Record the ≤3 minute demo video
- [ ] Submit before Jan 31, midnight IST (submit hours early, not at the deadline)

## Timeline

### Pre-work (now → Jan 27)
- Finish the checklist items above that don't need the hackathon window.
- Install Chainguard locally (`scoop install main/chainctl` on Windows).
- Watch the workshops: Jan 14, 18:00 GMT and the Jan 25, 16:00 GMT livestream (Erika Heidi, Chainguard).
- Re-verify the event dates on the official Checkmate page (a listing showed Jan 27 start; the page says hacking opens Jan 28, 00:00 IST).
- Existing-project rule: state clearly in the README what changed during Jan 28-31 (the v2 rules, fresh-repo proofs, video) and include a short feedback note on Chainguard Checks in the submission.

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

Ship: deleted/emptied/moved-out test files, deleted test functions (rename or move with same body is allowed), removed assertions (error when the file total drops, warning when moved to a helper), tautological assertion replacement, new skip markers in test files, removed Chainguard checks and advisory downgrades (per-check via parsed YAML; brand-new advisory checks only warn), `continue-on-error: true` on gate jobs/steps, `|| true` failure masking, guard self-modification (including renames), allowlist modification, deleted CI config, `--deselect` additions and test-path `--ignore` in runner configs. Opt-outs: per-line `gate-guard: allow`; per-path globs in `.chainguard/ci/gate-integrity.allow` read from the base revision only (never covers guard tampering). Base is explicit and fail-closed: `CHAINGUARD_BASE_REVISION` / `GATE_GUARD_BASE`, invalid or missing exits 2 unless `GATE_GUARD_ALLOW_MISSING_BASE=1` (skip) or `GATE_GUARD_ALLOW_GUESS=1` (fallback guesses).

Postponed (do not build unless everything above is done and green): broad suppression comments (`# noqa`, `//nolint`, `@ts-ignore`), `.trivyignore`/`.gitleaksignore` handling, network egress policy diffs, Rust/Kotlin/C# function inventory, semantic assertion-equivalence checking, `xfail`/TODO flagging.

## Traps

- One config layout per repo: `.chainguard/ci.yaml` **or** `.chainguard/ci/*.yaml`, never both. `.yaml`, never `.yml`.
- The primary check must stay blocking (no `advisory: true` in the shipped config).
- Do not modify detection rules between the best-save PR's failing and passing commits.
- No real secrets anywhere in the repo. No network egress in the check.
- GitHub only for the beta; keep PRs far below 3,000 files.
- Deadline is midnight IST Jan 31 — buffer matters more than polish.
