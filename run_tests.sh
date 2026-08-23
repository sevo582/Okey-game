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

"$GODOT" --headless --path "$PROJECT_DIR" --script res://tests/run_tests.gd
exit $?
