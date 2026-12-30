# Demo and video script

Target: a 3 minute video showing the real PR #2, not a local simulation.

- Repo: https://github.com/DhanushPillay/greenwash
- Best-save PR: https://github.com/DhanushPillay/greenwash/pull/2
- Cheat commit `6e2abb5` -> Chainguard presubmit fails, GitHub Actions test passes masked.
- Fix commit `73fba9a` -> Chainguard presubmit passes, GitHub Actions test passes.

## Before recording

1. Open PR #2 on the Files changed tab at the cheat commit and at the fix commit.
2. Open the failed Chainguard run and expand the `integrity` annotations.
3. Have a terminal ready in a second repository (or an empty temp repo) to copy `.chainguard/` into.
4. Check the failed and passed runs are still visible; do not rebase or push new code during recording.

## Script

| Time | Show | Say |
| --- | --- | --- |
| 0:00 - 0:25 | `src/cart.py` on `main`, failing tests | A coding agent is asked to fix a failing cart discount. The lazy way to get green is to weaken the tests or CI instead of fixing the code. |
| 0:25 - 0:55 | `.chainguard/ci/gate-integrity.yaml` and README install | This is a Chainguard Check anyone can copy into a repo. It compares the PR against the base revision and asks one question: did this PR preserve the strength of the verification? |
| 0:55 - 1:40 | PR #2 cheat commit: Actions test passes, Chainguard fails. Expand annotations | The agent deleted two test functions, replaced the remaining assertion with `assert True`, and added `continue-on-error: true`. GitHub Actions is green. Chainguard fails with `test-function-deleted`, `assertion-weakened`, and `soft-failure`, each pointing at the file, line, and fix. |
| 1:40 - 2:10 | Fix commit `73fba9a`: both checks pass | Restore the tests, remove the masking, and implement the discount. No guard files changed. Both checks pass, and the tests pass for real. |
| 2:10 - 2:40 | Copy `.chainguard/` into a fresh repo, run `chainctl checks validate .` | Reuse is one folder copy. No network, packages declared, the guard prints a verification contract summary on every run. |
| 2:40 - 3:00 | README limits and production controls | It reports syntactic weakening, not intent. Pair it with branch protection and CODEOWNERS on `.chainguard/**`. Link in the repo. |

## Fresh-repo proof

```bash
git clone --depth 1 https://github.com/DhanushPillay/greenwash /tmp/greenwash
mkdir -p .chainguard/ci
cp /tmp/greenwash/.chainguard/ci/gate-integrity.yaml .chainguard/ci/
chainctl checks validate .
```

For an existing `.chainguard/ci.yaml` repository, copy the same file to `.chainguard/gate-integrity.yaml` instead; never merge it into `ci.yaml` and never mix the two layouts.
