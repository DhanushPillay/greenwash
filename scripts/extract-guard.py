"""Extract the inline `script: |` block from gate-integrity.yaml.

Usage: python extract-guard.py <yaml-file> <output-file>
The extracted file is exactly what Chainguard runs, so local tests
(script/run-local-tests.sh) test the shipped artifact, not a copy of it.
"""
import sys


def main() -> None:
    src, dst = sys.argv[1], sys.argv[2]
    lines = open(src).read().splitlines()
    out, inside = [], False
    for ln in lines:
        if not inside:
            if ln.strip() == "script: |":
                inside = True
            continue
        if ln.strip() == "":
            out.append("")
        elif ln.startswith("      "):  # 6-space block-scalar indent
            out.append(ln[6:])
        else:
            break
    if not out:
        sys.exit(f"no script block found in {src}")
    open(dst, "w").write("\n".join(out) + "\n")


if __name__ == "__main__":
    main()
