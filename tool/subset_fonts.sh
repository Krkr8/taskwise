#!/usr/bin/env bash
# Cuts the designs' fonts (app/assets/fonts/) down to the characters the app
# needs (M22, docs/performance.md). The fonts as published (Google Fonts)
# cover many more scripts and carry hinting instructions; this keeps:
# - Latin with every accented letter (Western, Central and Eastern
#   European, Turkish, Vietnamese), Greek and Cyrillic, so a title typed in
#   those keeps the design's font;
# - in the Arabic fonts, Arabic, Persian and Urdu letters with their
#   presentation forms and joining (the layout tables stay);
# - punctuation, currency, arrows, maths and the symbols the app draws
#   (★ ✓ · – …).
# It drops the hinting (the app draws text smooth at every size, and the
# screenshots of every design stay the same) and the glyph names.
#
# The originals are in git (the commit before M22). To run it again:
#
#   python3 -m venv /tmp/fonttools && /tmp/fonttools/bin/pip install fonttools
#   git archive 51447ba app/assets/fonts | tar -x -C /tmp/original-fonts
#   PYFTSUBSET=/tmp/fonttools/bin/pyftsubset \
#     tool/subset_fonts.sh /tmp/original-fonts/app/assets/fonts
#
# Characters outside the subset show in the system's font in the apps; the
# web app shows the engine's default font (it fetches no fallback fonts).
set -euo pipefail

src=${1:?usage: tool/subset_fonts.sh <folder with the original .ttf files>}
out=$(cd "$(dirname "$0")/.." && pwd)/app/assets/fonts
pyftsubset=${PYFTSUBSET:-pyftsubset}

latin='U+0000-024F,U+0259,U+02B0-02FF,U+0300-036F,U+1E00-1EFF'
greek='U+0370-03FF'
cyrillic='U+0400-052F'
symbols='U+2000-206F,U+20A0-20CF,U+2100-215F,U+2190-21FF,U+2200-22FF,U+2300-23FF,U+25A0-25FF,U+2600-26FF,U+2700-27BF,U+FB00-FB06,U+FE00-FE0F,U+FFFD'
arabic='U+0600-06FF,U+0750-077F,U+0870-08FF,U+FB50-FDFF,U+FE70-FEFF'

for font in "$src"/*.ttf; do
  name=$(basename "$font")
  "$pyftsubset" "$font" \
    --unicodes="$latin,$greek,$cyrillic,$symbols,$arabic" \
    --layout-features='*' \
    --no-hinting \
    --glyph-names=false \
    --name-IDs='*' \
    --name-languages='*' \
    --notdef-outline \
    --output-file="$out/$name"
  printf '%-34s %8d -> %8d bytes\n' "$name" "$(stat -c%s "$font")" "$(stat -c%s "$out/$name")"
done
