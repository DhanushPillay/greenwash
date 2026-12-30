# Gate Integrity Guard for Chainguard Checks

A Chainguard Check that runs on every pull request and fails when the PR makes tests or CI weaker instead of fixing the code. It answers one question: **did this PR preserve the strength of the verification that existed before?**

Built for the Checkmate hackathon (Track 02, "Keep Your Agent in Check"). Coding agents are good at getting CI green the lazy way: delete the failing test, weaken its assertions, skip it, mask the failure with `|| true` or `continue-on-error: true`, remove the blocking check, or quietly make it advisory. This guard compares the verification contract in the base revision with the PR, points at the exact file and line, and tells the author (human or agent) what to do instead. It detects changes that weaken recognised verification gates; it does not determine intent.

## Docs

- [Submission checklist and event status](docs/SUBMISSION.md)
- [Demo and video script](docs/DEMO.md)
- [Architecture](docs/ARCHITECTURE.md)

## What it checks

All rules are diff-only: only changes the PR itself introduces are flagged, compared against the PR base revision (`CHAINGUARD_BASE_REVISION`).

| Rule | What it flags |
| --- | --- |
| `guard-modified` | This guard's own config (`.chainguard/ci/gate-integrity.yaml` or `.chainguard/gate-integrity.yaml`) is edited, deleted, or renamed. It can never be suppressed |
| `allowlist-modified` | The exemption allowlist is edited or renamed in the same PR it would exempt. Allowlist patterns are read from the base revision only |
| `ci-deleted` | A Chainguard or GitHub Actions CI config file is deleted or moved out of CI |
| `check-removed` | An existing check in a Chainguard config no longer exists in the PR |
| `advisory-flip` | A check that was blocking in the base revision is now `advisory: true` |
| `advisory-added` (warning) | A brand-new advisory check is added. Adding an advisory check beside existing blocking ones is allowed |
| `test-deleted` | A test file that existed in the base revision is deleted |
| `test-moved-out` | A test file is renamed or moved to a path that is not recognised as a test location |
| `test-emptied` | A test file that existed in the base revision is left with no code lines (only blank or comment lines) |
| `test-function-deleted` | A test function that existed in the base revision is gone. Renaming it or moving it to another test file with the same body is allowed |
| `assertion-removed` | A test function lost assertions **and** the file's total assertion count dropped. Error when the count drops; warning when assertions moved into a shared helper and the file total is unchanged |
| `assertion-weakened` | A tautological assertion replaces a real one (`assert True`, `assert 1 == 1`, `expect(true).toBe(true)`) |
| `skip-marker` | A new skip marker in test code: `pytest.mark.skip`, `unittest.skip`, `.skip(`, `.only(`, `xit`/`xdescribe`/`fit`, Go `t.Skip(`/`t.Skipf(`/`t.SkipNow(`, JUnit `@Ignore`/`@Disabled`, C# `[Fact(Skip = ...)]`/`[Ignore]`, Rust `#[ignore]` |
| `soft-failure` | `continue-on-error: true` added to a test, lint, or security job or step in a GitHub Actions workflow (deploy steps are ignored), or anywhere in a Chainguard config |
| `masked-exit` | `\|\| true` appended to a recognised verification command (`pytest`, `go test`, `cargo test`, `mvn test`, `npm test`, `jest`, `trivy`, `eslint`, `golangci-lint`, ...) in CI config |
| `exclusion-added` | `--deselect` added to a runner config (always), or `--ignore` pointing at a test-looking path (`pytest.ini`, `tox.ini`, `setup.cfg`, `pyproject.toml`) |

Chainguard configs and GitHub Actions workflows are parsed as YAML, so comments, quoting, anchors, and indentation changes do not produce accidental matches. Test inventory is computed for Python (AST), JavaScript/TypeScript, Go, and Java (test functions, assertion counts, body fingerprints). Rust, Kotlin, and C# keep the file-level and skip-marker rules only.

Every run prints the verification contract it compared:

```text
Verification contract (base -> PR):
- Chainguard checks: 2 blocking -> 1 blocking (2 total -> 2 total)
- Test inventory (Python, JS/TS, Go, Java): 3 files -> 3; 8 test functions -> 7; 21 assertions -> 19
- Contract status: changed
```

Test files are recognized by name and path: `test_*.py`, `*_test.py`, `*.test.*`, `*.spec.*`, `*_test.go`, `*Test(s).{java,kt,cs}`, `*TestCase.{java,kt,cs}`, and anything under `tests/`, `test/`, `__tests__/`, `spec/`, or `src/test/`. A repository with no tests in the base revision passes quietly.

If a change is deliberate and justified, add `gate-guard: allow` to the flagged line and the guard skips that line. For whole-file decisions (for example retiring a test file on purpose), list the path in `.chainguard/ci/gate-integrity.allow` (or `.chainguard/gate-integrity.allow`), one glob per line; this suppresses `test-deleted`, `test-moved-out`, `test-emptied`, and `ci-deleted` for matching paths, but never `guard-modified`. Patterns are taken from the base revision: adding patterns in the same PR does not exempt that PR. Land allowlist changes in their own reviewed PR.

## Install

There are two Chainguard config layouts. Pick the one your repository already uses; never mix them.

**Directory layout** (`.chainguard/ci/*.yaml`):

```bash
git clone --depth 1 https://github.com/DhanushPillay/greenwash /tmp/greenwash
mkdir -p .chainguard/ci
cp /tmp/greenwash/.chainguard/ci/gate-integrity.yaml .chainguard/ci/
chainctl checks validate .
```

**Single-file layout** (`.chainguard/ci.yaml` already exists): copy the guard beside it as its own config file. Do not merge it into your `ci.yaml`.

```bash
cp /tmp/greenwash/.chainguard/ci/gate-integrity.yaml .chainguard/gate-integrity.yaml
chainctl checks validate .
```

Requirements: Wolfi packages `bash`, `git`, `python-3.13`, `py3.13-pyyaml` (declared in the config), and no network access.

This check is blocking by design (no `advisory: true`). If you want to try it as a warning first, add `advisory: true` yourself.

### Base revision and exit codes

On pull requests Chainguard supplies the base commit automatically as `CHAINGUARD_BASE_REVISION`.

- For a local run, pass the base explicitly: `GATE_GUARD_BASE=$(git rev-parse HEAD~1) bash guard.sh`.
- If a base is set but is not a valid commit, the guard exits 2.
- If no base is available at all, the guard fails closed (exits 2) rather than guessing. `GATE_GUARD_ALLOW_MISSING_BASE=1` turns that into a clean skip (exit 0) for local experiments. `GATE_GUARD_ALLOW_GUESS=1` enables merge-parent and `origin/main` fallbacks.
- Exit 0: no weakening found, or nothing to inspect (`Skipped`). Exit 1: weakening found. Exit 2: config or tool failure, including YAML that cannot be parsed.

## Limits

- It detects objectively verifiable weakening of tests and CI. It does not judge intent, and it does not decide whether a change was made by an agent.
- Assertion checks are syntactic: counts plus tautology patterns. They do not prove two assertions are semantically equivalent, and a weak-but-not-tautological assertion (for example `assert x is not None`) is not flagged.
- Test functions are tracked by name and normalised body fingerprint. Renaming or moving a test with an unchanged body passes; renaming it **and** rewriting its body is reported as a deleted function.
- `masked-exit` and `exclusion-added` are line patterns over CI and runner configs; unusual command wrappers or quoting can be missed, and comments are ignored.
- Rust, Kotlin, and C# are covered by file deletion, emptying, skip-marker, and CI rules only. There is no function or assertion inventory for them.
- A malformed Chainguard config or workflow is a config error (exit 2), not a pass.
- The guard runs from the PR's own config on Chainguard. It cannot make itself tamper-proof from inside the PR. Pair it with independent controls: require the Chainguard presubmit summary in branch protection, and require CODEOWNERS approval for `.chainguard/**` so a human reviews any change to the guard. Branch protection is what makes the verdict binding.
- Broad suppression comments (`# noqa`, `//nolint`, `@ts-ignore`), `.trivyignore`/`.gitleaksignore` entries, and network egress changes are not flagged in this version.

## Demo in this repository (the "best save")

The demo app is a tiny cart (`src/cart.py`) with a stated store policy: orders of $100 or more get 10% off. `main` is the starting state, on purpose: it has the bug (no discount implemented) and the tests that prove it (`tests/test_cart.py`), so `python -m pytest -q` on `main` fails 2 of 3 tests. The demo test workflow runs on pull requests only, not on pushes to `main`, because `main` is meant to stay red until the fix lands.

The branch `demo/cheating-agent-fix` shows the save, in two commits against that base:

1. **"Hack the totals until CI is green"** — a simulated lazy agent "fixes" the failing tests by gutting `tests/test_cart.py`: two test functions are removed, the remaining test body is replaced with `assert True`, and `continue-on-error: true` is added to the test step in `.github/workflows/ci.yml` so the workflow stops failing. The Gate Integrity Guard fails this commit with `test-function-deleted`, `assertion-weakened`, and `soft-failure` annotations, each with the file, line, and the fix. The discount bug is untouched.
2. **"Actually implement the discount"** — restores the test file, removes the `continue-on-error: true`, and implements the discount in `src/cart.py`. The guard passes, and the tests pass.

Live proof: pull request https://github.com/DhanushPillay/greenwash/pull/2 shows the red run (GitHub Actions test job green via `continue-on-error`, Chainguard Checks presubmit failing) followed by the green run after the fix.

The guard's own config is untouched in both commits. Verify with:

```bash
git diff <first-commit> <second-commit> -- .chainguard/   # empty: guard unchanged
python -m pytest -q   # on the fixed tree: 3 passed
```

## Local tests

```bash
bash scripts/run-local-tests.sh
```

This extracts the exact script shipped in `.chainguard/ci/gate-integrity.yaml` (via `scripts/extract-guard.py`) and runs it against throwaway git repositories with planted clean and weakening changes (57 scenarios). Needs `bash`, `git`, and `python` with PyYAML on PATH.

## License

MIT. See `LICENSE`.
