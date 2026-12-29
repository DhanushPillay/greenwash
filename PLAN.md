# Checkmate plan (solo)

Goal: ship a reusable Chainguard Check for **Track 02 (Rook), "Keep Your Agent in Check"** — the CI Gate Integrity Guard described in `README.md`. One deliverable: copy the `.chainguard/` folder into any repo and it works.

## Status

- [x] Registered on WeMakeDevs (Chainguard onboarding shown as done on the event page)
- [x] Concept locked: static diff-based guard, two rule families (test integrity + CI weakening), zero network, git+bash only. No autonomous agent, no deleted-test-only detector.
- [x] Scaffold built in this repo: `.chainguard/ci/gate-integrity.yaml`, demo app (`src/cart.py`), tests, local test harness (`scripts/run-local-tests.sh`)
- [ ] Guard script passes the local test harness (8 cases)
- [ ] `chainctl checks validate .` passes (offline validation, no login needed)
- [ ] Demo branch `demo/cheating-agent-fix` created: commit 1 red (deleted test + advisory flip), commit 2 green (real fix); guard script unchanged between them
- [ ] Copy `.chainguard/` into a fresh throwaway repo and verify it still validates and behaves (this is what judges do with finalists)
- [ ] Push to a public GitHub repo, connect Chainguard Checks (`chainctl develop init`), open the demo as a real PR and confirm the red/green "best save" on GitHub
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

Ship: deleted/emptied tests, new skip markers in test files, advisory flips on existing CI config, `continue-on-error: true`, deleted CI config, `--ignore`/`--deselect` additions in runner configs. Opt-out marker: `gate-guard: allow`.

Postponed (do not build unless everything above is done and green): broad suppression comments (`# noqa`, `//nolint`, `@ts-ignore`), `.trivyignore`/`.gitleaksignore` handling, network egress policy diffs, stripped-assertion detection, `xfail`/TODO flagging.

## Traps

- One config layout per repo: `.chainguard/ci.yaml` **or** `.chainguard/ci/*.yaml`, never both. `.yaml`, never `.yml`.
- The primary check must stay blocking (no `advisory: true` in the shipped config).
- Do not modify detection rules between the best-save PR's failing and passing commits.
- No real secrets anywhere in the repo. No network egress in the check.
- GitHub only for the beta; keep PRs far below 3,000 files.
- Deadline is midnight IST Jan 31 — buffer matters more than polish.
