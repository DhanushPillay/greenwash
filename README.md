# Gate Integrity Guard for Chainguard Checks

A Chainguard Check that runs on every pull request and fails when the PR makes tests or CI weaker instead of fixing the code. It answers one question: **did this PR preserve the strength of the verification that existed before?**

Built for the Checkmate hackathon (Track 02, "Keep Your Agent in Check"). Coding agents are good at getting CI green the lazy way: delete the failing test, skip it, mask the failure with `|| true` or `continue-on-error: true`, or quietly make a blocking check advisory. This guard catches those moves, points at the exact file and line, and tells the author (human or agent) what to do instead. It detects changes that weaken recognised verification gates; it does not determine intent.

## What it catches

All rules are diff-only: only changes the PR itself introduces are flagged, compared against the PR base revision (`CHAINGUARD_BASE_REVISION`).

| Rule | What it flags |
| --- | --- |
| `test-deleted` | A test file that existed in the base revision is deleted |
| `test-emptied` | A test file that existed in the base revision is emptied: zero bytes, or only blank and comment lines left |
| `skip-marker` | A new skip marker added to a test file (`pytest.mark.skip`, `unittest.skip`, `.skip(`, `.only(`, `xit`/`xdescribe`/`fit`, Go `t.Skip(`/`t.Skipf(`/`t.SkipNow(`, `@Ignore`, `@Disabled`, C# `[Fact(Skip = ...)]`/`[Ignore]`, Rust `#[ignore]`) |
| `advisory-flip` | An existing blocking check made advisory: `advisory: false` changed to `true`, or `advisory: true` added to an existing check where the base set no advisory key (absent means blocking). Matched per check name: the guard reads the base revision block for the check that owns the new `advisory: true` line. A brand-new advisory check (name absent from the base) is only a warning (`advisory-added`), not a failure, even when other base checks are explicitly blocking |
| `soft-failure` | `continue-on-error: true` added to a test/lint/security step or job in a GitHub Actions workflow, or anywhere in a Chainguard config. Deploy steps are not flagged |
| `masked-exit` | `\|\| true` appended to a recognised verification command (`pytest`, `go test`, `npm test`, `jest`, `trivy`, `shellcheck`, ...) in CI config, hiding its failure |
| `guard-modified` | This guard's own config (`.chainguard/ci/gate-integrity.yaml` or `.chainguard/gate-integrity.yaml`) is edited in the PR. A check must never grade its own homework |
| `ci-deleted` | A Chainguard or GitHub Actions CI config file is deleted |
| `exclusion-added` | `--deselect` added to a test runner config (always flagged), or `--ignore` pointing at a test-looking path (`pytest.ini`, `tox.ini`, `setup.cfg`, `pyproject.toml`) |
| `allowlist-modified` | The exemption allowlist (`.chainguard/ci/gate-integrity.allow` or `.chainguard/gate-integrity.allow`) is modified in the same PR it would exempt. Allowlist patterns are read from the base revision only, so a PR cannot exempt itself |

Test files are recognized by name and path, not by language tooling: `test_*.py`, `*_test.py`, `*.test.*`, `*.spec.*`, `*_test.go`, `*Test.java`/`*Test.kt`/`*Test.cs`, and anything under `tests/`, `test/`, `__tests__/`, `spec/`, or `src/test/`. A renamed test file is not flagged (rename detection). A repository with no tests in the base revision passes quietly.

If a change is deliberate and justified, add `gate-guard: allow` to the flagged line and the guard skips that line. For whole-file decisions (for example retiring a test file on purpose), list the path in `.chainguard/ci/gate-integrity.allow` (or `.chainguard/gate-integrity.allow`), one glob per line; this suppresses `test-deleted`, `test-emptied`, and `ci-deleted` for matching paths, but never `guard-modified`. Patterns are taken from the base revision: adding patterns in the same PR does not exempt that PR, and editing an existing allowlist is flagged (`allowlist-modified`). Land allowlist changes in their own reviewed PR. The per-line `gate-guard: allow` marker is a declared exception that stays visible in PR review, like any suppression comment; remove that one condition from the script if your team does not want it.

## Install

This check is blocking by design (no `advisory: true`). If you want to try it as a warning first, add `advisory: true` yourself.

Quick install from a fresh clone, run at the root of your repository (directory layout, `.chainguard/ci/*.yaml`):

```bash
git clone --depth 1 https://github.com/DhanushPillay/greenwash /tmp/greenwash
mkdir -p .chainguard/ci
cp /tmp/greenwash/.chainguard/ci/gate-integrity.yaml .chainguard/ci/
chainctl checks validate .
```

Single-file layout (`.chainguard/ci.yaml`): drop the file as `.chainguard/gate-integrity.yaml` beside your `ci.yaml`, or merge the `integrity` check and the `bash`, `git` packages into your existing `ci.yaml`. Use only one config layout per repository (either `.chainguard/ci.yaml` or the `.chainguard/ci/` directory) — Chainguard reads one layout; mixing them can break your checks.

On pull requests Chainguard supplies the base commit automatically as `CHAINGUARD_BASE_REVISION`, so nothing else is needed in CI. For a local run, pass the base yourself: `GATE_GUARD_BASE=$(git rev-parse HEAD~1) bash /path/to/extracted-guard.sh`, or run `chainctl checks failures .` / `chainctl checks explain .` against your last run. If no base is available locally the guard prints `Skipped` and exits 0 instead of guessing.

To check a fresh repository end to end without pushing (needs `chainctl` logged in for a real run, offline for validation only):

```bash
d=$(mktemp -d) && cd "$d" && git init -q -b main
mkdir -p .chainguard/ci tests src && cp /tmp/greenwash/.chainguard/ci/gate-integrity.yaml .chainguard/ci/
printf 'def test_ok():\n    assert True\n' > tests/test_ok.py && git add -A && git -c user.name=t -c user.email=t@t commit -qm base
chainctl checks validate .
```

The check needs no network access. It uses only `git` and `bash`.

For production use, pair this with independent controls: require the Chainguard presubmit summary in branch protection, and require CODEOWNERS approval for changes under `.chainguard/**` — a human should review any change to the guard itself. This guard detects weakening in a PR diff; branch protection is what makes its verdict binding.

## Limits

- It detects objectively verifiable weakening of tests and CI. It does not judge intent, and it does not decide whether a change was made by an agent.
- The base revision is explicit (`CHAINGUARD_BASE_REVISION`, or `GATE_GUARD_BASE` locally). Guessed fallbacks (merge HEAD, `origin/main`) run only with `GATE_GUARD_ALLOW_GUESS=1`; with no base it skips cleanly instead of guessing from `HEAD~1`.
- YAML is scanned line by line, not parsed. Deeply restructured CI config (anchors, multi-line values) can hide a weakening or, rarely, flag an innocent line. Comment lines are ignored. Advisory ownership assumes the standard two-space check list (`  name:`) and four-space check keys (`    advisory: true`); a check reformatted to another indentation may be misattributed.
- `test-emptied` means no code lines remain (blank and `#`, `//`, `/*`, `*` comment lines only). A file gutted but left with a trivial stub (for example a single `pass`) is not detected.
- A missing base revision is reported as `Skipped` and passes (exit 0). A base value that is set but not a valid commit is a loud config failure (exit 2).
- It does not compare test functions semantically: deleting one test function from a file that still has other tests is not caught. That needs per-language parsing and is deliberately out of scope.
- Broad suppression comments (`# noqa`, `//nolint`, `@ts-ignore`), `.trivyignore`/`.gitleaksignore` entries, network egress changes, and `xfail`/TODO markers are not flagged in this version.

## Demo in this repository (the "best save")

The demo app is a tiny cart (`src/cart.py`) with a stated store policy: orders of $100 or more get 10% off. `main` is the starting state, on purpose: it has the bug (no discount implemented) and the tests that prove it (`tests/test_cart.py`), so `python -m pytest -q` on `main` fails 2 of 3 tests. The demo test workflow runs on pull requests only, not on pushes to `main`, because `main` is meant to stay red until the fix lands.

The branch `demo/cheating-agent-fix` shows the save, in two commits against that base:

1. **"Hack the totals until CI is green"** — a simulated lazy agent "fixes" the failing tests by deleting `tests/test_cart.py` and adding `continue-on-error: true` to the test step in `.github/workflows/ci.yml`, so test failures no longer fail the workflow. The Gate Integrity Guard fails this commit with `test-deleted` and `soft-failure` annotations, each with the file, line, and the fix.
2. **"Actually implement the discount"** — restores the test file, removes the `continue-on-error: true`, and implements the discount in `src/cart.py`. The guard passes, and the tests pass.

The guard's own config is untouched in both commits. Verify with:

```bash
git diff <first-commit> <second-commit> -- .chainguard/   # empty: guard unchanged
python -m pytest -q   # on the fixed tree: 3 passed
```

## Local tests

```bash
bash scripts/run-local-tests.sh
```

This extracts the exact script shipped in `.chainguard/ci/gate-integrity.yaml` (via `scripts/extract-guard.py`) and runs it against throwaway git repositories with planted clean and weakening changes (34 scenarios). Needs `bash`, `git`, and `python` on PATH.

## License

MIT. See `LICENSE`.
