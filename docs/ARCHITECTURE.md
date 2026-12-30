# Architecture

One file does everything: `.chainguard/ci/gate-integrity.yaml`. Its `script: |` block is the whole Check: a bash wrapper with one embedded Python program. Keeping it inline means copying the `.chainguard/` folder is the install, with no helper paths, execute bits, or drift between files.

## Runtime

- Wolfi packages: `bash`, `git`, `python-3.13`, `py3.13-pyyaml`. Declared in the Check's `environment.packages`.
- No `network:` block, so the Check runs with no egress.
- Blocking by default; no `advisory: true` in the shipped config.
- Timeout 5 minutes; the guard typically finishes in a few seconds.

## Flow

1. **Resolve the base revision.** `CHAINGUARD_BASE_REVISION` on Chainguard PR runs, or `GATE_GUARD_BASE` locally. A set but invalid value exits 2. With no base the guard fails closed (exit 2) unless `GATE_GUARD_ALLOW_MISSING_BASE=1` skips or `GATE_GUARD_ALLOW_GUESS=1` permits merge-parent and `origin/main` guesses.
2. **Collect the diff.** `git diff -U0 -M` for added lines and `git diff --name-status -M -z` for statuses. Rename detection is on so renames can be inspected under both paths.
3. **Bash pass over statuses and added lines.** File-level rules: deleted, emptied, moved-out test files; deleted CI config; modified guard or allowlist paths including renames. Line-level rules on added lines: skip markers, `|| true` masking on verification commands, exclusion flags in runner configs.
4. **Python pass.** PyYAML parses Chainguard configs and GitHub Actions workflows for checks, `advisory`, jobs, steps, and `continue-on-error`. Test inventory is built for both base and PR: files, test functions, assertions, normalised body fingerprints. Findings are collected with file, line, rule, and remediation text.
5. **Render.** Bash prints annotations (`::error file=...,line=...,title=rule::message`) errors first, then warnings, capped at 50, followed by a summary with base, mode, files inspected, and the verification contract counts. Exit 0 when no errors, 1 when findings exist, 2 on tool or config failure.

## Test inventory

| Language | Parser | Test function match | Assertion match |
| --- | --- | --- | --- |
| Python | `ast` | `test*` functions and methods in `Test*` classes | `assert`, `assert*` calls, `raises`, `warns` |
| JS/TS | braces + regex | `it`/`test` calls, including `.only`, `.skip`, `.todo`, `.concurrent` | `expect(`, `assert(` |
| Go | braces + regex | `func TestX(...)` | `t.Error*`, `t.Fatal*`, `t.Fail*`, `assert.*`, `require.*` |
| Java | braces + regex | methods after `@Test` | `assert*`, `assertThat`, `Assertions.*` |

Comparison for modified and renamed test files:

- A base test function missing by name is looked up by body fingerprint across all PR test files. Found elsewhere: rename or move, allowed. Not found: `test-function-deleted`.
- Tautological assertions (`assert True`, `assert 1 == 1`, `expect(true).toBe(true)`) trigger `assertion-weakened`.
- A test function with fewer assertions triggers `assertion-removed` as an error only when the file's total assertion count also drops; if the file total is unchanged (assertions moved into a helper), it is a warning.

Rust, Kotlin, and C# have no function inventory; file-level and skip-marker rules still apply.

## Trust boundary

The guard runs from the PR's own config, so it cannot make itself tamper-proof from inside the PR. `guard-modified` makes any edit to the guard config visible and failing, but the real controls are branch protection requiring the Chainguard presubmit summary and CODEOWNERS approval for `.chainguard/**`. The per-line `gate-guard: allow` marker is a visible declared exception; allowlist patterns are read only from the base revision.

## Verification

- Local harness: `scripts/run-local-tests.sh` extracts the exact inline script and runs 57 throwaway-repo scenarios. It covers clean passes, every rule, renames, invalid YAML, missing and invalid bases, adoption PRs, 4-space indentation, and annotation escaping.
- Validator: `chainctl checks validate .` passes on the root repo, a fresh copy containing only `.chainguard/`, and a single-file layout with `.chainguard/ci.yaml` plus `.chainguard/gate-integrity.yaml`.
- Live: PR #2 shows the cheat commit failing while GitHub Actions passes masked, and the fix commit passing both.
