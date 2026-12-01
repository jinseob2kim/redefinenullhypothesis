#!/usr/bin/env bash
# Build everything from the single source manuscript/redefinenullhypothesis_stats.qmd
#   - PDF + DOCX
#   - first revision files (submission/rev1st/response/):
#       manuscript_revised.docx / .pdf, manuscript_revised_marked.docx (changes against
#       submission/manuscript.docx, the originally submitted version), supplementary_code.zip,
#       response_letter.docx, cover_letter.docx (from the .md files in the same folder)
#   - manuscript/arxiv_submission/ + redefinenullhypothesis_arxiv.zip (pdfLaTeX source for arXiv)
# The original submission files in submission/ are kept unchanged: they are the baseline for the marked version.
# Usage: bash manuscript/build.sh   (from the repository root or anywhere)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC=redefinenullhypothesis_stats
OUT="$ROOT/submission/rev1st/response"
cd "$ROOT/manuscript"

quarto render "$SRC.qmd"            # renders pdf and docx

# First revision files
mkdir -p "$OUT"
cp "$SRC.docx" "$OUT/manuscript_revised.docx"
cp "$SRC.pdf"  "$OUT/manuscript_revised.pdf"
python3 -E mark_changes.py "$ROOT/submission/manuscript.docx" "$SRC.docx" "$OUT/manuscript_revised_marked.docx"
rm -f "$OUT/supplementary_code.zip"
(cd "$ROOT" && zip -qr "$OUT/supplementary_code.zip" code -x 'code/output/*' 'code/data/*')
for f in response_letter cover_letter; do
  [ -f "$OUT/$f.md" ] && quarto pandoc "$OUT/$f.md" -o "$OUT/$f.docx"
done

# arXiv package (same source, LaTeX output)
rm -rf arxiv_submission redefinenullhypothesis_arxiv.zip
mkdir -p arxiv_submission/figures
cp "${SRC}_files/figure-pdf/"*.pdf arxiv_submission/figures/
{ echo '\pdfoutput=1'; sed "s|${SRC}_files/figure-pdf/|figures/|g" "$SRC.tex"; } > arxiv_submission/redefinenullhypothesis_arxiv.tex
(cd arxiv_submission && zip -qr ../redefinenullhypothesis_arxiv.zip .)

echo "Built: $OUT/{manuscript_revised.docx,manuscript_revised.pdf,manuscript_revised_marked.docx,supplementary_code.zip,response_letter.docx,cover_letter.docx}, manuscript/redefinenullhypothesis_arxiv.zip"
