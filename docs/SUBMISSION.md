# Checkmate submission

Event: WeMakeDevs Checkmate, the AI Security Hackathon. Track 02 (Rook), "Keep Your Agent in Check".
Repo: https://github.com/DhanushPillay/greenwash (public, MIT).
Chainguard org: `greenwash` (`bf2f282e19935122cb72288e345cdd37fceeb4ec`).

## Status

- [x] Registered on WeMakeDevs; Chainguard onboarding done.
- [x] Guard built: `.chainguard/ci/gate-integrity.yaml`, single inline file, blocking, no network.
- [x] Local harness passes: 57 scenarios, 0 failed (`bash scripts/run-local-tests.sh`).
- [x] `chainctl checks validate .` passes for the root repo, a fresh `.chainguard/`-only copy, and the single-file companion layout.
- [x] Demo branch `demo/cheating-agent-fix` rebuilt on the v2 guard: cheat commit `6e2abb5` fails, fix commit `73fba9a` passes; guard script is byte-identical in both (`a0b9b20062e83f4be8b40af613898378`), `.chainguard/` diff is empty, pytest 3/3 on the fix.
- [x] Live best save on PR #2: https://github.com/DhanushPillay/greenwash/pull/2
  - Cheat `6e2abb5`: Chainguard presubmit failed (run `110716a5-a092-44c2-90cb-0d2eb7f14595`) while the GitHub Actions test job passed masked by `continue-on-error`.
  - Fix `73fba9a`: Chainguard presubmit passed (run `a0e4da29-d4c3-41ed-91c8-b62e70f795a2`) and GitHub Actions test passed.
- [ ] Record the <=3 minute demo video. Script: [DEMO.md](DEMO.md).
- [ ] Submit before Jan 31, midnight IST. Submit hours early.
- [ ] Re-verify the event dates on the official page (one listing showed Jan 27 start; the event page says hacking opens Jan 28, 00:00 IST).

## Submission checklist

- Public GitHub repo with README, open-source license, and at least one Check in `.chainguard/`.
- One best-save PR: planted problem makes the Check fail, the fix makes it pass without weakening the Check. PR #2 is that PR; do not fast-forward merge `demo/cheating-agent-fix` into `main`.
- Demo video, 3 minutes or less, covering problem, catch, fix, pass, and how someone else installs it.
- Existing project: state clearly what changed during Jan 28-31 (v2 guard rules, fresh-repo proofs, video) and add a short feedback note on Chainguard Checks.
- No real secrets in the repo; pull requests stay far below 3,000 files.

## Rules recap

Shipped: deleted, emptied, or moved-out test files; deleted test functions; removed assertions; tautological assertion replacement; new skip markers; removed Chainguard checks and per-check advisory downgrades; `continue-on-error: true` on gate jobs or steps; `|| true` failure masking; guard self-modification including renames; allowlist modification; deleted CI config; `--deselect` and test-path `--ignore` additions.

Opt-outs: per-line `gate-guard: allow`; per-path globs in `.chainguard/ci/gate-integrity.allow`, read from the base revision only and never covering guard tampering.

Postponed on purpose: broad suppression comments (`# noqa`, `//nolint`, `@ts-ignore`), `.trivyignore`/`.gitleaksignore` handling, network egress policy diffs, Rust/Kotlin/C# function inventory, semantic assertion equivalence, `xfail`/TODO flagging.

## Traps

- One config layout per repo: `.chainguard/ci.yaml` or `.chainguard/ci/*.yaml`, never both. `.yaml`, never `.yml`.
- Keep the shipped check blocking (no `advisory: true`).
- Do not change detection rules between the failing and passing commits of the best-save PR.
- No network egress in the check.
- The validator caps `description:` at 1024 characters.
