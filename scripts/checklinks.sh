#!/usr/bin/env bash

set -uo pipefail

ARTIFACT_DIR="${ARTIFACT_DIR:-/tmp/artifacts}"
[ ! -d "$ARTIFACT_DIR" ] && mkdir -p "$ARTIFACT_DIR"
TEMP_FILE=$(mktemp -p "$ARTIFACT_DIR" broken_links_XXXXXX)
WARN_FILE=$(mktemp -p "$ARTIFACT_DIR" warn_links_XXXXXX)

USER_AGENT="Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36"

for file in $(find . -type f -not -path "./.git/*" -not -path "./.tekton/*" -print); do
    grep -shEo "(http|https)://[a-zA-Z0-9._~:/?#@!\$&'()*+,;=%-]*" "$file" | sort -u | while IFS= read -r URL; do
        cleanurl=${URL%[.,;:]}
        [[ "$cleanurl" == *')' && "$cleanurl" != *'('* ]] && cleanurl=${cleanurl%)}
        requrl=${cleanurl%%#*}

        s=$(curl "$requrl" \
            -L --head --silent \
            --user-agent "$USER_AGENT" \
            --max-time 15 \
            --retry 2 --retry-delay 1 \
            --write-out '%{response_code}' -o /dev/null)

        case "$s" in
            403|429)
                echo "Path: $file"        >> "$WARN_FILE"
                echo "URL: $URL"          >> "$WARN_FILE"
                echo "Status: $s (not verified; bot-protection/rate-limit)" >> "$WARN_FILE"
                ;;
            4??|5??)
                echo "Path: $file"        >> "$TEMP_FILE"
                echo "URL: $URL"          >> "$TEMP_FILE"
                echo "Status: $s"         >> "$TEMP_FILE"
                ;;
            *)
                :
                ;;
        esac
    done
done

if [ -s "$WARN_FILE" ]; then
    echo "Warning: links that could not be verified (bot-protection/rate-limit):"
    cat "$WARN_FILE"
    echo
fi

if [ -s "$TEMP_FILE" ]; then
    echo "Broken links detected:"
    cat "$TEMP_FILE"
    exit 1
else
    echo "No broken links detected."
    exit 0
fi
