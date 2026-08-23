#!/usr/bin/env bash
# Okey projesinin birim testlerini headless calistirir.
#
# Kullanim:  GODOT=/yol/godot ./run_tests.sh
# `GODOT` verilmezse PATH icindeki `godot` kullanilir.
set -uo pipefail
GODOT="${GODOT:-godot}"
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Yeni `class_name` tanimlarinin taninmasi icin once proje ice aktarilir.
"$GODOT" --headless --path "$PROJECT_DIR" --import >/dev/null 2>&1

echo "--- 1/2: Birim testleri ---"
"$GODOT" --headless --path "$PROJECT_DIR" --script res://tests/run_tests.gd
UNIT_RESULT=$?

echo "--- 2/2: Uctan uca duman testi ---"
"$GODOT" --headless --path "$PROJECT_DIR" --script res://tests/run_smoke.gd
SMOKE_RESULT=$?

if [ $UNIT_RESULT -ne 0 ] || [ $SMOKE_RESULT -ne 0 ]; then
  echo "TESTLER BASARISIZ (birim: $UNIT_RESULT, duman: $SMOKE_RESULT)"
  exit 1
fi
echo "TUM TESTLER BASARILI"
exit 0
