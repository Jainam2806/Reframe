#!/usr/bin/env bash
# Fail when ReframeCore's line coverage is under the limit. Run after `swift test --enable-code-coverage`.
set -euo pipefail
cd "$(dirname "$0")/.."

limit="${1:-80}"
report="$(swift test --package-path Packages/ReframeKit --show-codecov-path)"

python3 - "$report" "$limit" <<'PY'
import json
import sys

report, limit = sys.argv[1], float(sys.argv[2])
files = json.load(open(report))["data"][0]["files"]
core = [f["summary"]["lines"] for f in files if "/Sources/ReframeCore/" in f["filename"]]
total = sum(lines["count"] for lines in core)
covered = sum(lines["covered"] for lines in core)
if total == 0:
    sys.exit("No ReframeCore lines in the coverage report.")
percent = 100 * covered / total
print(f"ReframeCore line coverage: {percent:.1f}% ({covered} of {total}), limit {limit:.0f}%")
sys.exit(0 if percent >= limit else 1)
PY
