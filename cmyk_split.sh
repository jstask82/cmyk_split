#!/bin/bash
set -euo pipefail

DPI=300
EXPORT_PSD=false
ENABLE_AA=false
INPUT_PDF=""

usage() {
    echo "Usage: ./cmyk_split.sh [options] path/to/document.pdf"
    echo "       (or drag and drop a PDF onto the script in the terminal)"
    echo ""
    echo "Options:"
    echo "  -r, --dpi <N>   Resolution in DPI (default: 300; e.g. 600 for choke/trapping checks)"
    echo "  --psd           Also export multi-channel PSD files (CMYK + Spot channels)"
    echo "  --aa            Enable anti-aliasing (off by default for accurate edge/choke checks)"
    echo "  -h, --help      Show this help message"
}

# 1. Parse arguments (flags allowed before or after the PDF path)
while [ "$#" -gt 0 ]; do
    case "$1" in
        -r|--dpi)
            if [ "$#" -lt 2 ]; then
                echo "Error: $1 requires a numeric DPI value."
                exit 1
            fi
            DPI="$2"
            shift 2
            ;;
        --psd)
            EXPORT_PSD=true
            shift
            ;;
        --aa)
            ENABLE_AA=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "Error: Unknown option '$1'."
            usage
            exit 1
            ;;
        *)
            if [ -n "$INPUT_PDF" ]; then
                echo "Error: Multiple input files specified."
                exit 1
            fi
            INPUT_PDF="$1"
            shift
            ;;
    esac
done

if [ -z "$INPUT_PDF" ]; then
    echo "Error: No file specified."
    usage
    exit 1
fi

case "$DPI" in
    ''|*[!0-9]*)
        echo "Error: DPI must be a positive integer (got '$DPI')."
        exit 1
        ;;
esac
if [ "$DPI" -le 0 ]; then
    echo "Error: DPI must be greater than 0."
    exit 1
fi

# 2. Check if the file exists and is actually a PDF (macOS bash 3.2 compatible)
if [ ! -f "$INPUT_PDF" ]; then
    echo "Error: The file '$INPUT_PDF' does not exist."
    exit 1
fi

case "$INPUT_PDF" in
    *.[Pp][Dd][Ff]) ;;
    *)
        echo "Error: The file '$INPUT_PDF' is not a PDF."
        exit 1
        ;;
esac

# 3. Check if Ghostscript (gs) is installed
if ! command -v gs >/dev/null 2>&1; then
    echo "Error: Ghostscript (gs) is not installed."
    exit 1
fi

# 4. Prepare the output directory (PDF name + "_Separations")
FILENAME=$(basename -- "$INPUT_PDF")
BASENAME="${FILENAME%.*}"
DIRNAME=$(dirname -- "$INPUT_PDF")
OUT_DIR="$DIRNAME/${BASENAME}_Separations"

mkdir -p "$OUT_DIR"

# Remove stale outputs for this PDF so removed spot channels don't linger
rm -f "$OUT_DIR/${BASENAME}_"*.tif
if [ "$EXPORT_PSD" = true ]; then
    rm -f "$OUT_DIR/${BASENAME}_"*.psd
fi

echo "=========================================="
echo "Starting color separation via Ghostscript..."
echo "File:   $FILENAME"
echo "Target: $OUT_DIR"
echo "DPI:    $DPI | Overprint: enabled | Anti-aliasing: $ENABLE_AA | PSD: $EXPORT_PSD"
echo "=========================================="

# 5. Common Ghostscript flags for accurate CMYK + Spot Color separation
GS_COMMON_ARGS=(
    -dNOPAUSE
    -dBATCH
    -dSAFER
    -dOverprint=/enable
    -dMaxSpots=60
    -r"$DPI"
)

if [ "$ENABLE_AA" = true ]; then
    GS_COMMON_ARGS+=(-dTextAlphaBits=4 -dGraphicsAlphaBits=4)
fi

# 6. Export per-channel separation TIFFs (+ CMYK composite)
gs -sDEVICE=tiffsep \
   "${GS_COMMON_ARGS[@]}" \
   -sOutputFile="$OUT_DIR/${BASENAME}_%d.tif" \
   "$INPUT_PDF"

# 7. Optional: Export multi-channel PSD (CMYK + Spot channels for overlay inspection)
if [ "$EXPORT_PSD" = true ]; then
    echo "------------------------------------------"
    echo "Exporting multi-channel PSD (CMYK + Spot)..."
    gs -sDEVICE=psdcmyk \
       "${GS_COMMON_ARGS[@]}" \
       -sOutputFile="$OUT_DIR/${BASENAME}_%d.psd" \
       "$INPUT_PDF"
fi

join_lines() {
    printf '%s\n' "$1" | awk 'NR > 1 { printf ", " } { printf "%s", $0 } END { printf "\n" }'
}

# 8. Summarize detected process and spot channels
NL=$'\n'
PROCESS_CHANNELS=""
SPOT_CHANNELS=""

for f in "$OUT_DIR/${BASENAME}_"*").tif"; do
    [ -e "$f" ] || continue
    fname="${f##*/}"
    rest="${fname#"${BASENAME}_"}"
    page_prefix="${rest%%(*}"
    case "$page_prefix" in
        ''|*[!0-9]*) continue ;;
    esac
    channel="${rest#"${page_prefix}("}"
    channel="${channel%).tif}"

    case "$channel" in
        Cyan|Magenta|Yellow|Black)
            case "${NL}${PROCESS_CHANNELS}${NL}" in
                *"${NL}${channel}${NL}"*) ;;
                *) PROCESS_CHANNELS="${PROCESS_CHANNELS}${PROCESS_CHANNELS:+${NL}}${channel}" ;;
            esac
            ;;
        *)
            case "${NL}${SPOT_CHANNELS}${NL}" in
                *"${NL}${channel}${NL}"*) ;;
                *) SPOT_CHANNELS="${SPOT_CHANNELS}${SPOT_CHANNELS:+${NL}}${channel}" ;;
            esac
            ;;
    esac
done

ORDERED_PROCESS=""
for c in Cyan Magenta Yellow Black; do
    case "${NL}${PROCESS_CHANNELS}${NL}" in
        *"${NL}${c}${NL}"*) ORDERED_PROCESS="${ORDERED_PROCESS}${ORDERED_PROCESS:+${NL}}${c}" ;;
    esac
done

echo "=========================================="
echo "✅ Done! The channels have been exported."
if [ -n "$ORDERED_PROCESS" ]; then
    echo "Process channels: $(join_lines "$ORDERED_PROCESS")"
fi
if [ -n "$SPOT_CHANNELS" ]; then
    echo "Spot channels:    $(join_lines "$SPOT_CHANNELS")"
else
    echo "Spot channels:    (none detected)"
fi
echo "=========================================="
