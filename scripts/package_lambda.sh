#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE_FILE="$ROOT_DIR/lambda/security_group_remediation.py"
ZIP_FILE="$ROOT_DIR/lambda/security_group_remediation.zip"

if [[ ! -f "$SOURCE_FILE" ]]; then
  echo "ERROR: Lambda source file not found: $SOURCE_FILE" >&2
  exit 1
fi

python3 - "$SOURCE_FILE" "$ZIP_FILE" <<'PY'
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

source = Path(sys.argv[1])
output = Path(sys.argv[2])

entry = ZipInfo("security_group_remediation.py")
entry.date_time = (2020, 1, 1, 0, 0, 0)
entry.compress_type = ZIP_DEFLATED

with ZipFile(output, "w") as archive:
    archive.writestr(entry, source.read_bytes())

print(f"Created: {output}")
PY
