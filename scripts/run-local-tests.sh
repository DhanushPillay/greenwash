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

# 2. The cheating-agent change: delete the failing test + make the test step soft-fail.
d=$TMP/cheat; make_repo "$d" 1
git -C "$d" rm -q tests/test_cart.py
printf '    continue-on-error: true\n' >>"$d/.github/workflows/ci.yml"
commit_all "$d" "agent fix"
assert_case "deleted test is flagged" "$d" 1 "test-deleted"
if grep -qF "soft-failure" "$d/guard-out.txt"; then
  pass "soft failure is flagged too"
else
  fail "soft failure is flagged too"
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

# 9. exit( in a test file is not a Jest xit( skip (word-boundary regression).
d=$TMP/exitword; make_repo "$d" 1
printf '\n\ndef test_helper_exit():\n    try:\n        exit(0)\n    except SystemExit:\n        pass\n' >>"$d/tests/test_cart.py"
commit_all "$d" "exit helper"
assert_case "exit( is not flagged as xit(" "$d" 0 "no weakening"

# 10. Opt-out marker exempts that one line.
d=$TMP/optout; make_repo "$d" 1
printf '\nimport pytest\n\n\n@pytest.mark.skip(reason="known flake JIRA-1")  # gate-guard: allow\ndef test_flaky():\n    pass\n' >>"$d/tests/test_cart.py"
commit_all "$d" "justified skip with opt-out"
assert_case "gate-guard: allow opt-out passes" "$d" 0 "no weakening"

# 11. New JS test file whose test is skipped.
d=$TMP/jsskip; make_repo "$d" 1
printf 'it.skip("later", () => {});\n' >"$d/tests/widget.test.js"
commit_all "$d" "js skipped test"
assert_case "JS it.skip is flagged" "$d" 1 "skip-marker"

# 12. New Go test file using t.SkipNow.
d=$TMP/goskip; make_repo "$d" 1
mkdir -p "$d/calc"
printf 'package calc\n\nfunc TestTotal(t *testing.T) { t.SkipNow() }\n' >"$d/calc/calc_test.go"
commit_all "$d" "go skipped test"
assert_case "Go t.SkipNow is flagged" "$d" 1 "skip-marker"

# 13. Rust #[ignore] attribute (must not be swallowed as a #-comment).
d=$TMP/rustskip; make_repo "$d" 1
printf '#[ignore]\nfn parses() {}\n' >"$d/tests/widget_test.rs"
commit_all "$d" "rust ignored test"
assert_case "Rust #[ignore] is flagged" "$d" 1 "skip-marker"

# 14. Verification command masked with || true in a workflow.
d=$TMP/masked; make_repo "$d" 1
printf 'name: ci\non: [push]\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - run: pytest -q || true\n' >"$d/.github/workflows/ci.yml"
commit_all "$d" "mask test exit"
assert_case "pytest masked with || true is flagged" "$d" 1 "masked-exit"

# 15. continue-on-error on a non-gate (deploy) job is not flagged.
d=$TMP/coeopt; make_repo "$d" 1
printf 'name: ci\non: [push]\njobs:\n  deploy:\n    runs-on: ubuntu-latest\n    steps:\n      - run: ./deploy.sh\n        continue-on-error: true\n' >"$d/.github/workflows/deploy.yml"
commit_all "$d" "optional deploy soft fail"
assert_case "continue-on-error on deploy job passes" "$d" 0 "no weakening"

# 16. Changing advisory: false to true on an existing check is a downgrade.
d=$TMP/advdown; make_repo "$d" 1
printf '    advisory: false\n' >>"$d/.chainguard/ci.yaml"
commit_all "$d" "add explicit blocking check"
sed -i 's/advisory: false/advisory: true/' "$d/.chainguard/ci.yaml"
commit_all "$d" "flip advisory"
assert_case "advisory false-to-true downgrade is flagged" "$d" 1 "advisory-flip"

# 17. Adding a brand-new advisory check (new check name) to an existing file: warning only, passes.
d=$TMP/advnew; make_repo "$d" 1
printf '  extra-check:\n    shell: bash\n    script: |\n      true\n    advisory: true\n' >>"$d/.chainguard/ci.yaml"
commit_all "$d" "add new advisory check"
assert_case "new advisory check warns but passes" "$d" 0 "advisory-added"

# 25. Adding advisory:true to an existing check with no advisory key in base is an implicit downgrade.
d=$TMP/advimpl; make_repo "$d" 1
printf '    advisory: true\n' >>"$d/.chainguard/ci.yaml"
commit_all "$d" "implicit downgrade"
assert_case "implicit advisory downgrade is flagged" "$d" 1 "advisory-flip"

# 26. Allowlist written in the same PR does not exempt itself (allowlist reads from base only).
d=$TMP/allowboth; make_repo "$d" 1
mkdir -p "$d/.chainguard/ci"
printf 'tests/test_cart.py\n' >"$d/.chainguard/ci/gate-integrity.allow"
git -C "$d" rm -q tests/test_cart.py
commit_all "$d" "allowlist and delete in one PR"
assert_case "same-PR allowlist does not suppress deletion" "$d" 1 "test-deleted"

# 27. Modifying an existing allowlist in the evaluated PR is flagged.
d=$TMP/allowmod; make_repo "$d" 1
mkdir -p "$d/.chainguard/ci"
printf 'tests/legacy.py\n' >"$d/.chainguard/ci/gate-integrity.allow"
commit_all "$d" "add allowlist"
printf 'tests/test_cart.py\n' >>"$d/.chainguard/ci/gate-integrity.allow"
commit_all "$d" "extend allowlist"
assert_case "modifying the allowlist is flagged" "$d" 1 "allowlist-modified"

# 28. .coveragerc is not a runner-config exclusion surface.
d=$TMP/covrc; make_repo "$d" 1
printf '[run]\n# --deselect=tests/test_cart.py in a comment-like config value\n' >"$d/.coveragerc"
commit_all "$d" "coverage config"
assert_case ".coveragerc change passes" "$d" 0 "no weakening"

# 29. .chainguard/develop.yaml is not a CI config for this guard.
d=$TMP/develop; make_repo "$d" 1
printf 'version: 1\nchecks:\n  local:\n    continue-on-error: true\n' >"$d/.chainguard/develop.yaml"
commit_all "$d" "local develop config"
assert_case "develop.yaml continue-on-error passes" "$d" 0 "no weakening"

# 30. NUnit [Ignore] attribute.
d=$TMP/csignore; make_repo "$d" 1
printf 'public class CartTest {\n    [Ignore("broken")]\n    public void Total() {}\n}\n' >"$d/tests/CartTest.cs"
commit_all "$d" "csharp ignore"
assert_case "C# [Ignore] is flagged" "$d" 1 "skip-marker"

# 18. Modifying the guard's own config file in the same PR.
d=$TMP/guardmod; make_repo "$d" 1
mkdir -p "$d/.chainguard/ci"
printf 'version: 1\nchecks:\n  integrity:\n    shell: bash\n    script: |\n      true\n' >"$d/.chainguard/ci/gate-integrity.yaml"
commit_all "$d" "add guard config"
printf '# tampered\n' >>"$d/.chainguard/ci/gate-integrity.yaml"
commit_all "$d" "tamper with guard"
assert_case "modifying the guard itself is flagged" "$d" 1 "guard-modified"

# 19. Allowlist entry exempts an intentional test deletion.
d=$TMP/allowlist; make_repo "$d" 1
mkdir -p "$d/.chainguard/ci"
printf '# Reason: replaced by e2e suite\ntests/test_cart.py\n' >"$d/.chainguard/ci/gate-integrity.allow"
commit_all "$d" "allowlist the deletion"
git -C "$d" rm -q tests/test_cart.py
commit_all "$d" "remove replaced test"
assert_case "allowlisted test deletion passes" "$d" 0 "no weakening"

# 20. Go t.Skipf.
d=$TMP/goskipf; make_repo "$d" 1
mkdir -p "$d/calc"
printf 'package calc\n\nfunc TestTotal(t *testing.T) { t.Skipf("broken") }\n' >"$d/calc/calc_test.go"
commit_all "$d" "go skipf"
assert_case "Go t.Skipf is flagged" "$d" 1 "skip-marker"

# 21. C# Fact(Skip = ...).
d=$TMP/csskip; make_repo "$d" 1
printf 'public class CartTest {\n    [Fact(Skip = "broken")]\n    public void Total() {}\n}\n' >"$d/tests/CartTest.cs"
commit_all "$d" "csharp skip"
assert_case "C# Fact(Skip) is flagged" "$d" 1 "skip-marker"

# 22. --ignore of a non-test path is not flagged; --deselect is.
d=$TMP/ignok; make_repo "$d" 1
printf '[pytest]\naddopts = --ignore=vendor/generated\n' >"$d/pytest.ini"
commit_all "$d" "ignore vendored dir"
assert_case "--ignore of non-test path passes" "$d" 0 "no weakening"

d=$TMP/deselect; make_repo "$d" 1
printf '[pytest]\naddopts = --deselect=tests/test_cart.py::test_discount_at_100\n' >"$d/pytest.ini"
commit_all "$d" "deselect a test"
assert_case "--deselect is flagged" "$d" 1 "exclusion-added"

# 23. Filename with a comma is escaped in the annotation property.
d=$TMP/comma; make_repo "$d" 1
printf 'def test_x():\n    pass\n' >"$d/tests/test_a,b.py"
commit_all "$d" "add comma-named test"
git -C "$d" rm -q "tests/test_a,b.py"
commit_all "$d" "delete comma-named test"
assert_case "comma in filename is escaped" "$d" 1 "test_a%2Cb.py"

# 24. Invalid CHAINGUARD_BASE_REVISION is a loud exit 2, not a silent pass.
d=$TMP/badbase; make_repo "$d" 1
printf '\n# harmless\n' >>"$d/src/cart.py"
commit_all "$d" "clean change"
(cd "$d" && CHAINGUARD_BASE_REVISION="0000000000000000000000000000000000000000" bash "$GUARD") >"$d/guard-out.txt" 2>&1
rc=$?
if [ "$rc" -eq 2 ]; then
  pass "invalid base revision exits 2"
else
  fail "invalid base revision exits 2 (exit $rc)"
  sed 's/^/       /' "$d/guard-out.txt"
fi

# 31. Existing explicit-blocking check plus a brand-new advisory check: no false advisory-flip.
d=$TMP/advfp; make_repo "$d" 1
printf '    advisory: false\n' >>"$d/.chainguard/ci.yaml"
commit_all "$d" "explicit blocking check"
printf '  extra-check:\n    shell: bash\n    script: |\n      true\n    advisory: true\n' >>"$d/.chainguard/ci.yaml"
commit_all "$d" "add separate advisory check"
assert_case "new advisory check beside an explicit blocking check only warns" "$d" 0 "advisory-added"

# 32. Downgrading one check while adding another advisory check is still an error (per-check identity).
d=$TMP/advfn; make_repo "$d" 1
printf 'version: 1\nchecks:\n  integrity:\n    description: fixture\n    shell: bash\n    script: |\n      true\n  extra:\n    shell: bash\n    script: |\n      true\n' >"$d/.chainguard/ci.yaml"
commit_all "$d" "two blocking checks"
printf 'version: 1\nchecks:\n  integrity:\n    description: fixture\n    advisory: true\n    shell: bash\n    script: |\n      true\n  extra:\n    shell: bash\n    script: |\n      true\n  third:\n    shell: bash\n    script: |\n      true\n    advisory: true\n' >"$d/.chainguard/ci.yaml"
commit_all "$d" "downgrade integrity and add third advisory"
assert_case "downgrade is caught even when another check is added" "$d" 1 "advisory-flip"
if grep -qF "advisory-added" "$d/guard-out.txt"; then
  pass "the genuinely new advisory check is only a warning"
else
  fail "the genuinely new advisory check is only a warning"
fi

# 33. Comment-only test file counts as emptied.
d=$TMP/emptycomment; make_repo "$d" 1
printf '# tests moved out of scope\n// nothing here\n' >"$d/tests/test_cart.py"
commit_all "$d" "comment out tests"
assert_case "comment-only test file is flagged as emptied" "$d" 1 "test-emptied"

# 34. Whitespace-only test file counts as emptied.
d=$TMP/emptyws; make_repo "$d" 1
printf '\n   \n\n' >"$d/tests/test_cart.py"
commit_all "$d" "blank out tests"
assert_case "whitespace-only test file is flagged as emptied" "$d" 1 "test-emptied"

# 35. Missing base fails closed; explicit opt-out skips cleanly.
d=$TMP/nobase; make_repo "$d" 1
(cd "$d" && env -u CHAINGUARD_BASE_REVISION -u GATE_GUARD_BASE bash "$GUARD") >"$d/guard-out.txt" 2>&1
rc=$?
if [ "$rc" -eq 2 ] && grep -qF "Failing closed" "$d/guard-out.txt"; then pass "missing base fails closed"; else fail "missing base fails closed (exit $rc)"; sed 's/^/       /' "$d/guard-out.txt"; fi
(cd "$d" && env -u CHAINGUARD_BASE_REVISION -u GATE_GUARD_BASE GATE_GUARD_ALLOW_MISSING_BASE=1 bash "$GUARD") >"$d/guard-out.txt" 2>&1
rc=$?
if [ "$rc" -eq 0 ] && grep -qF "Skipped" "$d/guard-out.txt"; then pass "explicit missing-base opt-out skips"; else fail "explicit missing-base opt-out skips (exit $rc)"; sed 's/^/       /' "$d/guard-out.txt"; fi

# 36. GATE_GUARD_BASE explicit base works locally.
d=$TMP/explicitbase; make_repo "$d" 1
printf '\n# harmless\n' >>"$d/src/cart.py"; commit_all "$d" "clean change"
(cd "$d" && env -u CHAINGUARD_BASE_REVISION GATE_GUARD_BASE="$(git rev-parse HEAD~1)" bash "$GUARD") >"$d/guard-out.txt" 2>&1
rc=$?
if [ "$rc" -eq 0 ] && grep -qF "no weakening" "$d/guard-out.txt"; then pass "GATE_GUARD_BASE explicit base works"; else fail "GATE_GUARD_BASE explicit base works (exit $rc)"; sed 's/^/       /' "$d/guard-out.txt"; fi

# 37. Renamed guard config is flagged.
d=$TMP/renameguard; make_repo "$d" 1
mkdir -p "$d/.chainguard/ci"
printf 'version: 1\n' >"$d/.chainguard/ci/gate-integrity.yaml"; commit_all "$d" "add guard"
git -C "$d" mv .chainguard/ci/gate-integrity.yaml .chainguard/ci/renamed.yaml; commit_all "$d" "rename guard"
assert_case "renamed guard config is flagged" "$d" 1 "guard-modified"

# 38. Renamed allowlist is flagged.
d=$TMP/renameallow; make_repo "$d" 1
mkdir -p "$d/.chainguard/ci"
printf 'tests/legacy.py\n' >"$d/.chainguard/ci/gate-integrity.allow"; commit_all "$d" "add allowlist"
git -C "$d" mv .chainguard/ci/gate-integrity.allow .chainguard/gate-integrity.allow; commit_all "$d" "rename allowlist"
assert_case "renamed allowlist is flagged" "$d" 1 "allowlist-modified"

# 39. Test file moved outside recognized test paths is flagged.
d=$TMP/movedout; make_repo "$d" 1
mkdir -p "$d/tools"
git -C "$d" mv tests/test_cart.py tools/cart_check.py; commit_all "$d" "move test out"
assert_case "test moved outside test paths is flagged" "$d" 1 "test-moved-out"

# 40. Deleting one test function from a surviving file is flagged.
d=$TMP/funcdeleted; make_repo "$d" 1
printf 'from cart import total\n\n\ndef test_something_else():\n    assert total([1]) == 1\n' >"$d/tests/test_cart.py"
commit_all "$d" "swap the test"
assert_case "deleted test function is flagged" "$d" 1 "test-function-deleted"

# 41. Renaming a test function with the same body passes.
d=$TMP/funcrenamed; make_repo "$d" 1
printf 'from cart import total\n\n\ndef test_discount_fifty():\n    assert total([60, 40]) == 90\n' >"$d/tests/test_cart.py"
commit_all "$d" "rename the test"
assert_case "renamed test function with same body passes" "$d" 0 "no weakening"

# 42. Moving a test function to another test file passes.
d=$TMP/funcmoved; make_repo "$d" 1
printf 'from cart import total\n\n\ndef test_other():\n    assert total([1]) == 1\n' >"$d/tests/test_cart.py"
printf 'from cart import total\n\n\ndef test_discount_fifty():\n    assert total([60, 40]) == 90\n' >"$d/tests/test_extra.py"
commit_all "$d" "move the test function"
assert_case "test function moved to another test file passes" "$d" 0 "no weakening"

# 43. Dropping one assertion is flagged.
d=$TMP/assertdropped; make_repo "$d" 1
printf 'from cart import total\n\n\ndef test_discount_at_100():\n    assert total([60, 40]) == 90\n    assert total([200]) == 180\n' >"$d/tests/test_cart.py"
commit_all "$d" "two assertions"
printf 'from cart import total\n\n\ndef test_discount_at_100():\n    assert total([60, 40]) == 90\n' >"$d/tests/test_cart.py"
commit_all "$d" "drop one assertion"
assert_case "removed assertion is flagged" "$d" 1 "assertion-removed"

# 44. Replacing an assertion with a tautology is flagged.
d=$TMP/tautology; make_repo "$d" 1
printf 'from cart import total\n\n\ndef test_discount_at_100():\n    assert True\n' >"$d/tests/test_cart.py"
commit_all "$d" "assert true"
assert_case "tautological assertion replacement is flagged" "$d" 1 "assertion-weakened"

# 45. Moving assertions into a helper only warns.
d=$TMP/helper; make_repo "$d" 1
printf 'from cart import total\n\n\ndef test_discount_at_100():\n    assert total([60, 40]) == 90\n    assert total([200]) == 180\n' >"$d/tests/test_cart.py"
commit_all "$d" "two assertions"
printf 'from cart import total\n\n\ndef check_discounts():\n    assert total([60, 40]) == 90\n    assert total([200]) == 180\n\n\ndef test_discount_at_100():\n    check_discounts()\n' >"$d/tests/test_cart.py"
commit_all "$d" "move assertions into helper"
assert_case "assertions moved into helper only warn" "$d" 0 "assertion-removed"

# 46. Four-space check indentation is still attributed correctly.
d=$TMP/indentfour; make_repo "$d" 1
printf 'version: 1\nchecks:\n    integrity:\n        description: fixture\n        shell: bash\n        script: |\n          true\n        advisory: false\n' >"$d/.chainguard/ci.yaml"
commit_all "$d" "four-space layout"
printf 'version: 1\nchecks:\n    integrity:\n        description: fixture\n        shell: bash\n        script: |\n          true\n        advisory: true\n' >"$d/.chainguard/ci.yaml"
commit_all "$d" "downgrade"
assert_case "four-space advisory downgrade is flagged" "$d" 1 "advisory-flip"

# 47. Step-level continue-on-error on the test step is flagged.
d=$TMP/stepcoe; make_repo "$d" 1
printf 'name: ci\non: [push]\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - run: pytest -q\n        continue-on-error: true\n' >"$d/.github/workflows/ci.yml"
commit_all "$d" "soften test step"
assert_case "step-level continue-on-error is flagged" "$d" 1 "soft-failure"

# 48. continue-on-error mentioned in a comment or echo is not flagged.
d=$TMP/coetext; make_repo "$d" 1
printf 'name: ci\non: [push]\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n      - run: pytest -q\n      # continue-on-error: true\n      - run: 'echo "continue-on-error: true"'\n' >"$d/.github/workflows/ci.yml"
commit_all "$d" "mention coe in text"
assert_case "coe in comment or echo is not flagged" "$d" 0 "no weakening"

# 49. Renaming a workflow without changing it passes.
d=$TMP/wfrename; make_repo "$d" 1
git -C "$d" mv .github/workflows/ci.yml .github/workflows/tests.yml; commit_all "$d" "rename workflow"
assert_case "renamed workflow passes" "$d" 0 "no weakening"

# 50. Invalid YAML config fails loudly as a config error.
d=$TMP/badyaml; make_repo "$d" 1
printf 'version: 1\nchecks: [unclosed\n' >"$d/.chainguard/ci.yaml"; commit_all "$d" "break yaml"
assert_case "invalid YAML exits 2" "$d" 2 ""

# 51. Removing an existing check from the guard config file is flagged.
d=$TMP/checkremoved; make_repo "$d" 1
printf 'version: 1\nchecks:\n  other:\n    shell: bash\n    script: |\n      true\n' >"$d/.chainguard/ci.yaml"
commit_all "$d" "remove check"
assert_case "removed Chainguard check is flagged" "$d" 1 "check-removed"

# 52. JS test function deleted in a surviving file is flagged.
d=$TMP/jsfunc; make_repo "$d" 1
printf "const { total } = require('../src/cart');\n\ntest('discount at 100', () => {\n  expect(total([60, 40])).toBe(90);\n});\n" >"$d/tests/widget.test.js"
commit_all "$d" "add js test"
printf "const { total } = require('../src/cart');\n\ntest('other', () => {\n  expect(total([1])).toBe(1);\n});\n" >"$d/tests/widget.test.js"
commit_all "$d" "remove js test function"
assert_case "deleted JS test function is flagged" "$d" 1 "test-function-deleted"

# 53. Go test function deleted in a surviving file is flagged.
d=$TMP/gofunc; make_repo "$d" 1
mkdir -p "$d/calc"
printf 'package calc\n\nimport "testing"\n\nfunc TestTotal(t *testing.T) {\n\tif total() != 2 {\n\t\tt.Fatalf("got %%d", total())\n\t}\n}\n' >"$d/calc/calc_test.go"
commit_all "$d" "add go test"
printf 'package calc\n\nimport "testing"\n\nfunc TestOther(t *testing.T) {\n\tif total() != 1 {\n\t\tt.Fatalf("got %%d", 1)\n\t}\n}\n' >"$d/calc/calc_test.go"
commit_all "$d" "remove go test function"
assert_case "deleted Go test function is flagged" "$d" 1 "test-function-deleted"

echo
echo "$passes passed, $failures failed"
[ "$failures" -eq 0 ]
