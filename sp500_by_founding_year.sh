#!/usr/bin/env bash

set -euo pipefail

CSV_URL="https://raw.githubusercontent.com/datasets/s-and-p-500-companies/refs/heads/main/data/constituents.csv"
SORT_ORDER="asc"
OUT_FILE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --url)
      CSV_URL="$2"
      shift 2
      ;;
    --desc)
      SORT_ORDER="desc"
      shift
      ;;
    --out)
      OUT_FILE="$2"
      shift 2
      ;;
    -h|--help)
      grep '^#' "$0" | sed 's/^#//'
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

TMP_CSV="$(mktemp /tmp/sp500_XXXXXX.csv)"
trap 'rm -f "$TMP_CSV"' EXIT

echo "Downloading CSV from: $CSV_URL" >&2

if command -v curl >/dev/null 2>&1; then
  curl -fsSL "$CSV_URL" -o "$TMP_CSV"
elif command -v wget >/dev/null 2>&1; then
  wget -q "$CSV_URL" -O "$TMP_CSV"
else
  echo "Error: need curl or wget installed." >&2
  exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "Error: python3 is required (used for robust CSV parsing)." >&2
  exit 1
fi
python3 - "$TMP_CSV" "$SORT_ORDER" "$OUT_FILE" << 'PYEOF'
import csv
import re
import sys

csv_path, sort_order, out_file = sys.argv[1], sys.argv[2], sys.argv[3]

YEAR_RE = re.compile(r"\d{4}")

rows = []
with open(csv_path, newline="", encoding="utf-8") as f:
    reader = csv.DictReader(f)
    for row in reader:
        name = row.get("Security", "").strip()
        location = row.get("Headquarters Location", "").strip() or "N/A"
        founded_raw = row.get("Founded", "").strip()

        # "Founded" can look like: "1902", "2013 (1888)", "1957/1977 (1997)",
        # or contain extra notes. Take the first 4-digit year for sorting;
        # keep the raw text for display.
        match = YEAR_RE.search(founded_raw)
        year_sort = int(match.group(0)) if match else 9999  # unknowns sort last

        rows.append((name, location, founded_raw or "N/A", year_sort))

reverse = (sort_order == "desc")
rows.sort(key=lambda r: r[3], reverse=reverse)

if out_file:
    with open(out_file, "w", newline="", encoding="utf-8") as f:
        writer = csv.writer(f)
        writer.writerow(["Company Name", "Headquarters Location", "Founded"])
        for name, location, founded, _ in rows:
            writer.writerow([name, location, founded])
    print(f"Saved {len(rows)} rows to {out_file}", file=sys.stderr)
else:
    # pretty column-aligned table on stdout
    name_w = max(len(r[0]) for r in rows) if rows else 12
    loc_w = max(len(r[1]) for r in rows) if rows else 20
    print(f"{'Company Name':<{name_w}}  {'Headquarters Location':<{loc_w}}  Founded")
    print("-" * (name_w + loc_w + 12))
    for name, location, founded, _ in rows:
        print(f"{name:<{name_w}}  {location:<{loc_w}}  {founded}")
PYEOF
