#!/usr/bin/env bash
# Checks a saved PR summary against a fresh collect.sh run, so "the numbers
# match" is verified by code instead of by eye. Works in any language: it
# matches numbers, paths and names, not the translated labels.
#
# Usage: check.sh <summary.md> [--lang CODE] [the same flags given to collect.sh]
#   --lang CODE  language the file must be in (en, pt, es...); default en.
#                With a template for it, every heading must come from that
#                template; without one, no heading may be left from a template.
# Exit codes: 0 all checks pass, 1 mismatches found (listed), 2 usage error.

FILE=${1:-}
[ -f "$FILE" ] || { echo "usage: check.sh <summary.md> [--lang CODE] [collect.sh flags]" >&2; exit 2; }
shift
LANG_CODE=en
ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --lang) [ -n "${2:-}" ] || { echo "ERROR: --lang needs a code, e.g. pt" >&2; exit 2; }
            LANG_CODE=$2; shift 2 ;;
    *)      ARGS+=("$1"); shift ;;
  esac
done
OUT=$(bash "$(dirname "$0")/collect.sh" ${ARGS[@]+"${ARGS[@]}"} 2>&1)
FAIL=0
bad() { echo "MISMATCH: $1"; FAIL=1; }

# Files changed line: **<label>:** N (+A / -D)
read -r N A D <<<"$(echo "$OUT" | sed -n 's/^TOTAL: \([0-9]*\) files +\([0-9]*\) -\([0-9]*\)$/\1 \2 \3/p')"
grep -Eq "^\*\*[^*]+:\*\* $N \(\+$A / -$D\)" "$FILE" \
  || bad "files line should read '$N (+$A / -$D)' (TOTAL)"

# One table row per file, same numbers; one per folder when the collector
# printed FOLDERS (too many files for a row each).
ROWS=$(echo "$OUT" | sed -n '/^== FOLDERS/,/^$/p' | sed '1d;/^$/d')
[ -n "$ROWS" ] || ROWS=$(echo "$OUT" | sed -n '/^== FILES/,/^TOTAL:/p' | sed '1d;$d')
while IFS=$'\t' read -r path add del _; do
  [ -z "$path" ] && continue
  if [ "$add" = "-" ]; then
    grep -Fq "| \`$path\` |" "$FILE" || bad "table is missing $path"
  else
    grep -Fq "| \`$path\` | $add / $del" "$FILE" || bad "table row for $path should start '$add / $del'"
  fi
done <<<"$ROWS"

# Commits line: **<label>:** <count> <word> <user.name>, plus every left-out author.
COUNT=$(echo "$OUT" | sed -n 's/^count: //p')
NAME=$(git config user.name)
grep -E "^\*\*[^*]+:\*\* $COUNT [^0-9]" "$FILE" | grep -Fq "$NAME" \
  || bad "commits line should start with $COUNT and name $NAME"
echo "$OUT" | sed -n 's/^commit: [0-9a-f]* \([^:]*\): .* (other author)$/\1/p' | sort -u | while read -r who; do
  grep -Fq "$who" "$FILE" || { echo "MISMATCH: $who's left-out commit is not mentioned"; exit 1; }
done || FAIL=1

# How to test: the section right before the files table, 2-5 numbered steps, no commands.
STEPS=$(awk '/^## /{n++; sec[n]=""; next} {sec[n]=sec[n] $0 "\n"} END{printf "%s", sec[n-1]}' "$FILE")
NSTEPS=$(echo "$STEPS" | grep -cE '^[0-9]+\. ')
{ [ "$NSTEPS" -ge 2 ] && [ "$NSTEPS" -le 5 ]; } || bad "How to test has $NSTEPS numbered steps (needs 2-5)"
# Commands show up in backticks or a code block; plain words like "make sure" don't count.
echo "$STEPS" | grep -Eq '^```|`(npm|npx|yarn|pnpm|make|pytest|cargo|go|node|python3?|bash|sh|curl)( |`)' \
  && bad "How to test contains a terminal command"

# Headings prove the language: the file is in the requested one (en unless told
# otherwise), and a translated file keeps no heading from another template.
TPL="$(dirname "$0")/../assets"
HEADS=$(grep '^## ' "$FILE")
if [ -f "$TPL/template.$LANG_CODE.md" ]; then
  EXTRA=$(echo "$HEADS" | grep -vxF -f <(grep '^## ' "$TPL/template.$LANG_CODE.md"))
  [ -n "$EXTRA" ] && bad "file should use template.$LANG_CODE.md headings; not in it: $(echo "$EXTRA" | tr '\n' '|')"
else
  LEFT=$(echo "$HEADS" | grep -xF -f <(cat "$TPL"/template.*.md | grep '^## '))
  [ -n "$LEFT" ] && bad "file should be fully in $LANG_CODE; untranslated headings: $(echo "$LEFT" | tr '\n' '|')"
fi

[ "$FAIL" = 0 ] && echo "CHECK OK"
exit $FAIL
