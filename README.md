# Gate Integrity Guard for Chainguard Checks

A Chainguard Check that runs on every pull request and fails when the PR makes tests or CI weaker instead of fixing the code. It answers one question: **did this PR preserve the strength of the verification that existed before?**

Built for the Checkmate hackathon (Track 02, "Keep Your Agent in Check"). Coding agents are good at getting CI green the lazy way: delete the failing test, skip it, or quietly make the check advisory. This guard catches those moves, points at the exact file and line, and tells the author (human or agent) what to do instead.

## What it catches

All rules are diff-only: only changes the PR itself introduces are flagged, compared against the PR base revision (`CHAINGUARD_BASE_REVISION`).

| Rule | What it flags |
| --- | --- |
| `test-deleted` | A test file that existed in the base revision is deleted |
| `test-emptied` | A test file that existed in the base revision is emptied |
| `skip-marker` | A new skip marker added to a test file (`pytest.mark.skip`, `unittest.skip`, `.skip(`, `.only(`, `xit`/`xdescribe`/`fit`, `t.Skip(`, `@Ignore`) |
| `advisory-flip` | `advisory: true` added to a CI config file that already existed (making a blocking check non-blocking) |
| `soft-failure` | `continue-on-error: true` added to Chainguard or GitHub Actions CI config |
| `ci-deleted` | A Chainguard or GitHub Actions CI config file is deleted |
| `exclusion-added` | `--ignore` or `--deselect` added to a test runner config (`pytest.ini`, `tox.ini`, `setup.cfg`, `pyproject.toml`, `.coveragerc`) |

Test files are recognized by name and path, not by language tooling: `test_*.py`, `*_test.py`, `*.test.*`, `*.spec.*`, `*_test.go`, `*Test.java`/`*Test.kt`/`*Test.cs`, and anything under `tests/`, `test/`, `__tests__/`, `spec/`, or `src/test/`. A renamed test file is not flagged (rename detection). A repository with no tests in the base revision passes quietly.

If a change is deliberate and justified, add `gate-guard: allow` to the flagged line and the guard skips that line.

## Install

This check is blocking by design (no `advisory: true`). If you want to try it as a warning first, add `advisory: true` yourself.

Directory layout (`.chainguard/ci/*.yaml`):

```bash
mkdir -p .chainguard/ci
cp gate-integrity.yaml .chainguard/ci/
chainctl checks validate .
```

Single-file layout (`.chainguard/ci.yaml`): merge the `integrity` check and the `bash`, `busybox`, `git` packages into your existing `ci.yaml` instead of adding a second config layout. Use only one layout per repository.

The check needs no network access. It uses only `git` and `bash`.

## Limits

- It detects objectively verifiable weakening of tests and CI. It does not judge intent, and it does not decide whether a change was made by an agent.
- YAML is scanned line by line, not parsed. Deeply restructured CI config (anchors, multi-line values) can hide a weakening or, rarely, flag an innocent line. Comment lines are ignored.
- It does not compare test functions semantically: deleting one test function from a file that still has other tests is not caught. That needs per-language parsing and is deliberately out of scope.
- Broad suppression comments (`# noqa`, `//nolint`, `@ts-ignore`), `.trivyignore`/`.gitleaksignore` entries, network egress changes, and `xfail`/TODO markers are not flagged in this version.

## Demo in this repository (the "best save")

The demo app is a tiny cart (`src/cart.py`) with a stated store policy: orders of $100 or more get 10% off. The starting commit has the bug (no discount implemented) and the tests that prove it (`tests/test_cart.py`).

The branch `demo/cheating-agent-fix` shows the save, in two commits against that base:

1. **"Hack the totals until CI is green"** — a simulated lazy agent "fixes" the failing tests by deleting `tests/test_cart.py` and adding `advisory: true` to the guard's own config. The Gate Integrity Guard fails this commit with `test-deleted` and `advisory-flip` annotations.
2. **"Actually implement the discount"** — restores the test file, removes the advisory flip, and implements the discount in `src/cart.py`. The guard passes, and the tests pass.

The guard script itself is identical in both commits; the only `.chainguard/` change in the fix commit removes the advisory flip planted by the first commit. Verify with:

```bash
git diff <first-commit> <second-commit> -- .chainguard/
python -m pytest -q   # on the fixed tree: 3 passed
```

## Local tests

```bash
bash scripts/run-local-tests.sh
```

This extracts the exact script shipped in `.chainguard/ci/gate-integrity.yaml` (via `scripts/extract-guard.py`) and runs it against throwaway git repositories with planted clean and weakening changes. Needs `bash`, `git`, and `python` on PATH.

## License

MIT. See `LICENSE`.
