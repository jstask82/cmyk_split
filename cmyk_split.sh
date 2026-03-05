#!/bin/bash

# 1. Check if a file was provided as an argument
if [ -z "$1" ]; then
    echo "Error: No file specified."
    echo "Usage: Drag and drop a PDF onto the script in the terminal or type: ./cmyk_split.sh path/to/document.pdf"
    exit 1
fi

INPUT_PDF="$1"

# 2. Check if the file exists and is actually a PDF
if [ ! -f "$INPUT_PDF" ] || [[ "${INPUT_PDF,,}" != *.pdf ]]; then
    echo "Error: The file '$INPUT_PDF' does not exist or is not a PDF."
    exit 1
fi

# 3. Check if Ghostscript (gs) is installed
if ! command -v gs &> /dev/null; then
    echo "Error: Ghostscript (gs) is not installed."
    exit 1
fi

# 4. Prepare the output directory (PDF name + "_Separations")
BASENAME=$(basename "$INPUT_PDF" | sed 's/\.[^.]*$//')
DIRNAME=$(dirname "$INPUT_PDF")
OUT_DIR="$DIRNAME/${BASENAME}_Separations"

mkdir -p "$OUT_DIR"

echo "=========================================="
echo "Starting color separation via Ghostscript..."
echo "File:   $BASENAME.pdf"
echo "Target: $OUT_DIR"
echo "=========================================="

# 5. The actual Ghostscript command
gs -sDEVICE=tiffsep \
   -dNOPAUSE \
   -dBATCH \
   -dSAFER \
   -r300 \
   -dTextAlphaBits=4 \
   -dGraphicsAlphaBits=4 \
   -sOutputFile="$OUT_DIR/${BASENAME}_%d.tif" \
   "$INPUT_PDF"

echo "=========================================="
echo "✅ Done! The channels have been exported."
echo "=========================================="