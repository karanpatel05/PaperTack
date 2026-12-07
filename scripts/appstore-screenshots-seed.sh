#!/usr/bin/env bash
# Seeds the three throwaway libraries the App Store screenshots are made from,
# one per language, from the synthetic samples only, with names in each
# language. AppStoreScreenshotsUITests adds the rest (a notebook, markup and
# the AI screens' documents). See docs/screenshots/appstore/README.md.
#
# Usage: scripts/appstore-screenshots-seed.sh [prefix]   (default /tmp/pt-appstore-lib-)
#   writes <prefix>en, <prefix>fr and <prefix>es, replacing any already there.
set -euo pipefail
cd "$(dirname "$0")/.."
PREFIX="${1:-/tmp/pt-appstore-lib-}"
S="$PWD/Samples"
scripts/swift.sh build --product papertack-seed >/dev/null
seed() { scripts/swift.sh run papertack-seed "$@"; }
for lang in en fr es; do
  case $lang in
    en) letter="Welcome Letter"; receipt="Receipt"; board="Whiteboard"; plan="Project Plan"; sketch="Sketch"; work="Work"; receipts="Receipts";;
    fr) letter="Lettre de bienvenue"; receipt="Reçu"; board="Tableau blanc"; plan="Plan du projet"; sketch="Croquis"; work="Travail"; receipts="Reçus";;
    es) letter="Carta de bienvenida"; receipt="Recibo"; board="Pizarra"; plan="Plan del proyecto"; sketch="Boceto"; work="Trabajo"; receipts="Recibos";;
  esac
  lib="$PREFIX$lang"
  src="$(mktemp -d)"
  rm -rf "${lib:?}"
  cp "$S/multilingual-letter.pdf" "$src/$letter.pdf"
  cp "$S/receipt-portrait-exif6.jpg" "$src/$receipt.jpg"
  cp "$S/whiteboard-300dpi.png" "$src/$board.png"
  cp "$S/rotated-page.pdf" "$src/$plan.pdf"
  cp "$S/transparent-ink.png" "$src/$sketch.png"
  seed "$lib" "$src/$sketch.png" "$src/$board.png"
  seed "$lib" "$src/$plan.pdf" --folder "$work"
  seed "$lib" "$src/$receipt.jpg" --folder "$receipts"
  seed "$lib" "$src/$letter.pdf"
  rm -rf "${src:?}"
done
echo "seeded ${PREFIX}en, ${PREFIX}fr and ${PREFIX}es"
