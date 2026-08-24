#!/usr/bin/env bash
# Web (tarayici) surumunu derler ve `docs/oyna/` klasorune koyar.
#
# Kullanim:  GODOT=/yol/godot ./build_web.sh
#
# Cikti GitHub Pages ile yayinlanabilir; iPhone/Android/masaustu tarayicilarda
# calisir. iOS Safari icin dis aktarma ayarinda "Thread Support" KAPALI olmalidir
# (export_presets.cfg -> variant/thread_support=false).
#
# Godot'un "Web" disa aktarma sablonlarinin kurulu olmasi gerekir:
#   Editor > Editor > Manage Export Templates > Download and Install
set -euo pipefail
GODOT="${GODOT:-godot}"
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="$PROJECT_DIR/build/web"
PUBLISH_DIR="$PROJECT_DIR/docs/oyna"

mkdir -p "$OUT_DIR"
echo "--- Web surumu derleniyor ---"
"$GODOT" --headless --path "$PROJECT_DIR" --export-release "Web" "$OUT_DIR/index.html"

echo "--- Yayin klasorune kopyalaniyor: docs/oyna ---"
mkdir -p "$PUBLISH_DIR"
rm -f "$PUBLISH_DIR"/index.*
cp "$OUT_DIR"/* "$PUBLISH_DIR"/
rm -f "$PUBLISH_DIR"/*.import   # Godot ice aktarma dosyalari yayinda gereksiz
printf '' > "$PROJECT_DIR/docs/.gdignore"

echo "Tamam. Yerelde denemek icin:"
echo "  cd docs/oyna && python3 -m http.server 8080"
echo "  Tarayicidan: http://localhost:8080"
