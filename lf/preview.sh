#!/bin/sh
set -eu

file="$1"
w="${2:-80}"
h="${3:-24}"

case "$(file -Lb --mime-type -- "$file")" in
    text/*|application/json|application/xml|application/javascript|application/x-shellscript)
        bat --color=always --style=plain --paging=never -- "$file"
        ;;
    image/*)
        chafa -s "${w}x${h}" -- "$file" 2>/dev/null || file -Lb -- "$file"
        ;;
    application/pdf)
        pdftotext "$file" - 2>/dev/null || file -Lb -- "$file"
        ;;
    application/zip)
        unzip -l -- "$file" 2>/dev/null || file -Lb -- "$file"
        ;;
    application/gzip|application/x-tar|application/x-compressed-tar|application/x-bzip2|application/x-xz)
        tar tf "$file" 2>/dev/null || file -Lb -- "$file"
        ;;
    *)
        file -Lb -- "$file"
        ;;
esac
