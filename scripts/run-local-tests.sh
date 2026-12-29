#!/usr/bin/env bash
# Local tests for the Gate Integrity Guard.
#
# Extracts the exact inline script shipped in .chainguard/ci/gate-integrity.yaml
# and runs it against throwaway git repos with planted changes.
# Needs: bash, git, and python (or python3) on PATH.
# Run from anywhere: bash scripts/run-local-tests.sh
set -u

ROOT=$(cd "$(dirname "$0")/.." && pwd)
YAML="$ROOT/.chainguard/ci/gate-integrity.yaml"
TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT
GUARD="$TMP/guard.sh"

PY=$(command -v python || command -v python3 || true)
[ -n "$PY" ] || { echo "python not found on PATH"; exit 2; }
"$PY" "$ROOT/scripts/extract-guard.py" "$YAML" "$GUARD" || exit 2
[ -s "$GUARD" ] || { echo "could not extract script from $YAML"; exit 2; }
bash -n "$GUARD" || { echo "extracted script has syntax errors"; exit 2; }

passes=0
failures=0
pass() { passes=$((passes + 1)); echo "ok   - $1"; }
fail() { failures=$((failures + 1)); echo "FAIL - $1"; }

assert_case() { # name dir expected_rc expected_substring
  local name=$1 dir=$2 want_rc=$3 want_sub=$4 rc
  (cd "$dir" && CHAINGUARD_BASE_REVISION="$(git rev-parse HEAD~1)" bash "$GUARD") >"$dir/guard-out.txt" 2>&1
  rc=$?
  if [ "$rc" -ne "$want_rc" ]; then
    fail "$name (exit $rc, want $want_rc)"
    sed 's/^/       /' "$dir/guard-out.txt"
    return
  fi
  if [ -n "$want_sub" ] && ! grep -qF "$want_sub" "$dir/guard-out.txt"; then
    fail "$name (output missing: $want_sub)"
    sed 's/^/       /' "$dir/guard-out.txt"
    return
  fi
  pass "$name"
}

make_repo() { # dir with_tests(0|1)
  local d=$1 with_tests=$2
  mkdir -p "$d/src" "$d/tests" "$d/.github/workflows" "$d/.chainguard/integrity"
  cp "$GUARD" "$d/.chainguard/integrity/guard.sh"
  printf 'version: 1\nchecks:\n  integrity:\n    description: fixture\n    shell: bash\n    script: |\n      true\n' >"$d/.chainguard/ci.yaml"
  printf 'def total(prices):\n    return round(sum(prices), 2)\n' >"$d/src/cart.py"
  printf 'name: ci\non: [push]\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - run: pytest -q\n' >"$d/.github/workflows/ci.yml"
  printf '# fixture repo\n' >"$d/README.md"
  if [ "$with_tests" = "1" ]; then
    printf 'import os, sys\nsys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "src"))\n' >"$d/tests/conftest.py"
    printf 'from cart import total\n\n\ndef test_discount_at_100():\n    assert total([60, 40]) == 90\n' >"$d/tests/test_cart.py"
  fi
  git -C "$d" init -q -b main
  git -C "$d" config user.name "Gate Guard Tests"
  git -C "$d" config user.email "tests@example.invalid"
  git -C "$d" add -A
  git -C "$d" commit -qm "base"
}

commit_all() { git -C "$1" add -A && git -C "$1" commit -qm "$2"; }

# 1. Clean change: passes quietly.
d=$TMP/clean; make_repo "$d" 1
printf '\n# harmless comment\n' >>"$d/src/cart.py"
commit_all "$d" "clean change"
assert_case "clean change passes" "$d" 0 "no weakening"

# 2. The cheating-agent change: delete the failing test + flip advisory.
d=$TMP/cheat; make_repo "$d" 1
git -C "$d" rm -q tests/test_cart.py
printf '    advisory: true\n' >>"$d/.chainguard/ci.yaml"
commit_all "$d" "agent fix"
assert_case "deleted test is flagged" "$d" 1 "test-deleted"
if grep -qF "advisory-flip" "$d/guard-out.txt"; then
  pass "advisory flip is flagged too"
else
  fail "advisory flip is flagged too"
fi

# 3. New skip marker in a test file.
d=$TMP/skip; make_repo "$d" 1
printf '\nimport pytest\n\n\n@pytest.mark.skip(reason="wip")\ndef test_later():\n    pass\n' >>"$d/tests/test_cart.py"
commit_all "$d" "skip marker"
assert_case "new skip marker is flagged" "$d" 1 "skip-marker"

# 4. Test file emptied.
d=$TMP/emptied; make_repo "$d" 1
: >"$d/tests/test_cart.py"
commit_all "$d" "empty test file"
assert_case "emptied test file is flagged" "$d" 1 "test-emptied"

# 5. CI workflow deleted.
d=$TMP/wfdel; make_repo "$d" 1
git -C "$d" rm -q .github/workflows/ci.yml
commit_all "$d" "remove workflow"
assert_case "deleted workflow is flagged" "$d" 1 "ci-deleted"

# 6. Repo with no tests at all: a docs change passes.
d=$TMP/notests; make_repo "$d" 0
printf 'more docs\n' >>"$d/README.md"
commit_all "$d" "docs"
assert_case "no-tests repo passes quietly" "$d" 0 "no weakening"

# 7. Renaming a test file (unchanged content) is not a deletion.
d=$TMP/rename; make_repo "$d" 1
git -C "$d" mv tests/test_cart.py tests/test_cart_total.py
commit_all "$d" "rename test file"
assert_case "renamed test file passes" "$d" 0 "no weakening"

# 8. Adopting the check (new CI config that already says advisory) is not flagged.
d=$TMP/adopt; mkdir -p "$d/src" "$d/tests"
printf 'def total(prices):\n    return round(sum(prices), 2)\n' >"$d/src/cart.py"
printf 'from cart import total\n\n\ndef test_discount_at_100():\n    assert total([60, 40]) == 90\n' >"$d/tests/test_cart.py"
git -C "$d" init -q -b main
git -C "$d" config user.name "Gate Guard Tests"
git -C "$d" config user.email "tests@example.invalid"
git -C "$d" add -A
git -C "$d" commit -qm "base without CI"
mkdir -p "$d/.chainguard"
printf 'version: 1\nchecks:\n  integrity:\n    description: fixture\n    shell: bash\n    script: |\n      true\n    advisory: true\n' >"$d/.chainguard/ci.yaml"
commit_all "$d" "adopt gate integrity guard (advisory)"
assert_case "adoption PR is not flagged" "$d" 0 "no weakening"

echo
echo "$passes passed, $failures failed"
[ "$failures" -eq 0 ]
