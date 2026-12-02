#!/usr/bin/env bash
# Collects everything pr-summary needs in one run, so the scope flags are built
# once and every number comes from git, not from the model's arithmetic.
#
# Usage: collect.sh [--since DATE] [--until DATE] [--all-authors] [--base REF] [-- PATH...]
#   --since/--until  absolute dates (YYYY-MM-DD); omit both to cover the whole branch
#   --all-authors    include everyone's commits (default: only the git user's)
#   --base REF       base ref to compare against (default: detected, remote first)
#   -- PATH...       limit the PATCH section to these paths (for large changes)
# Past 30 changed files it also prints FOLDERS: per-folder totals for the table.
#
# Exit codes: 0 ok, 2 no branch to describe (detached HEAD or on the base branch),
#             3 no commits match, 1 usage error.

DATES=()
ALL_AUTHORS=0
BASE=""
PATHS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --since|--until) [ -n "${2:-}" ] || { echo "ERROR: $1 needs a date" >&2; exit 1; }
                     DATES+=("$1=$2"); shift 2 ;;
    --all-authors)   ALL_AUTHORS=1; shift ;;
    --base)          BASE="${2:-}"; shift 2 ;;
    --)              shift; PATHS=("$@"); break ;;
    *) echo "ERROR: unknown option $1" >&2; exit 1 ;;
  esac
done

git rev-parse --git-dir >/dev/null 2>&1 || { echo "ERROR: not inside a git repository" >&2; exit 1; }

CURRENT=$(git branch --show-current)
if [ -z "$CURRENT" ]; then
  echo "STOP: detached HEAD. Switch to the feature branch first."; exit 2
fi

# Remote refs first: a stale local main would make merged commits look new.
if [ -z "$BASE" ]; then
  BASE=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)
fi
if [ -z "$BASE" ]; then
  for c in origin/main origin/master origin/develop main master develop; do
    if [ "$c" != "origin/$CURRENT" ] && [ "$c" != "$CURRENT" ] \
       && git rev-parse --verify --quiet "$c" >/dev/null; then
      BASE=$c; break
    fi
  done
fi
[ -n "$BASE" ] || { echo "STOP: no base branch found. Ask the user which branch the PR targets, then pass --base."; exit 2; }
if [ "${BASE#origin/}" = "$CURRENT" ]; then
  echo "STOP: the current branch ($CURRENT) is the base branch. Switch to the feature branch first."; exit 2
fi

NAME=$(git config user.name)
EMAIL=$(git config user.email)
AUTHOR=()
if [ "$ALL_AUTHORS" = 0 ]; then
  [ -n "$EMAIL" ] && AUTHOR+=(--author="$EMAIL")
  [ -n "$NAME" ]  && AUTHOR+=(--author="$NAME")
fi

# ${X[@]+"${X[@]}"} expands an empty array safely on bash 3.2 (macOS).
log() { git log "$BASE..HEAD" --no-merges ${DATES[@]+"${DATES[@]}"} "$@"; }
mine() { log ${AUTHOR[@]+"${AUTHOR[@]}"} "$@"; }

echo "== SCOPE"
echo "branch: $CURRENT"
echo "base: $BASE (show as: ${BASE#origin/})"
if [ ${#AUTHOR[@]} -gt 0 ]; then echo "author: $NAME <$EMAIL>"; else echo "author: everyone"; fi
if [ ${#DATES[@]} -gt 0 ]; then echo "period: ${DATES[*]}"; else echo "period: whole branch"; fi

echo; echo "== COMMITS"
COMMITS=$(mine --format="%h %s (%an, %ad)" --date=short)
if [ -z "$COMMITS" ]; then
  echo "none"
  echo; echo "== RECENT COMMITS ON THE BRANCH (to fix the period or author)"
  git log "$BASE..HEAD" --no-merges --format="%h %an %ad %s" --date=short -10
  exit 3
fi
echo "$COMMITS"
echo "count: $(echo "$COMMITS" | wc -l | tr -d ' ')"

echo; echo "== NOT INCLUDED (tell the user)"
# Each left-out commit is listed with hash and author, so a summary that cites
# one (e.g. code the PR merges from it) names the right commit instead of guessing.
SELECTED=$(mine --format="%H")
if [ ${#AUTHOR[@]} -gt 0 ]; then
  OTHERS=$(log --format="%H %h %an: %s" | grep -vF "$SELECTED" | cut -d' ' -f2-)
  [ -n "$OTHERS" ] && echo "$OTHERS" | sed 's/^/commit: /; s/$/ (other author)/'
fi
if [ ${#DATES[@]} -gt 0 ]; then
  OUTSIDE=$(git log "$BASE..HEAD" --no-merges ${AUTHOR[@]+"${AUTHOR[@]}"} --format="%H %h %an: %s" \
    | grep -vF "$SELECTED" | cut -d' ' -f2-)
  [ -n "$OUTSIDE" ] && echo "$OUTSIDE" | sed 's/^/commit: /; s/$/ (outside the period)/'
fi

# When every commit on the branch is selected, the branch diff is exact and is
# what the PR page shows. Otherwise only a sum over the selected commits keeps
# the left-out work out, at the cost of counting a line changed twice, twice.
echo
if [ ${#DATES[@]} -eq 0 ] && [ -z "${OTHERS:-}" ]; then
  echo "== FILES (branch diff, as the PR page shows it; binary files show as -)"
  NUMSTAT=$(git diff --numstat "$BASE...HEAD")
else
  echo "== FILES (sum over the selected commits, so a line changed in two commits counts twice; binary files show as -)"
  NUMSTAT=$(mine --numstat --format="")
fi
# Renames come as "dir/{old => new}/f" or "old => new"; keep only the new path,
# as the PR page does.
STATS=$(echo "$NUMSTAT" | awk -F'\t' 'NF==3 {
    f=$3
    if (f ~ / => /) {
      if (match(f, /\{[^}]* => [^}]*\}/)) {
        in_ = substr(f, RSTART + 1, RLENGTH - 2); sub(/^.* => /, "", in_)
        f = substr(f, 1, RSTART - 1) in_ substr(f, RSTART + RLENGTH)
      } else sub(/^.* => /, "", f)
      gsub(/\/\/+/, "/", f); sub(/^\//, "", f)
    }
    if (!(f in seen)) { seen[f]=1; order[++n]=f }
    if ($1=="-") bin[f]=1; else { a[f]+=$1; d[f]+=$2 }
  }
  END {
    for (i=1; i<=n; i++) { f=order[i]
      if (bin[f]) printf "%s\t-\t-\n", f; else printf "%s\t+%d\t-%d\n", f, a[f], d[f]
      ta+=a[f]; td+=d[f] }
    printf "TOTAL: %d files +%d -%d\n", n, ta, td
  }')
echo "$STATS"
CHANGED=$(echo "$STATS" | tail -1 | awk '{gsub(/[+-]/,""); print $4+$5}')

# A table of hundreds of files can't be read in 60 seconds. Past MAX_ROWS files,
# group them by folder: two levels deep (src/components/), or one level when
# that still gives more than MAX_ROWS groups. Root files group as ./
MAX_ROWS=30
folders() {
  echo "$STATS" | sed '$d' | awk -F'\t' -v d="$1" '{
      n = split($1, p, "/"); k = ""
      if (n == 1) k = "./"; else for (i = 1; i < n && i <= d; i++) k = k p[i] "/"
      c[k]++
      if ($2 != "-") { a[k] += substr($2, 2); r[k] += substr($3, 2) }
    }
    END { for (k in c) printf "%s\t+%d\t-%d\t%d %s\n", k, a[k], r[k], c[k], (c[k] == 1 ? "file" : "files") }' | sort
}
NFILES=$(echo "$STATS" | tail -1 | awk '{print $2}')
if [ "$NFILES" -gt "$MAX_ROWS" ]; then
  FOLDERS=$(folders 2)
  [ "$(echo "$FOLDERS" | wc -l)" -gt "$MAX_ROWS" ] && FOLDERS=$(folders 1)
  echo; echo "== FOLDERS ($NFILES files: the table gets one row per folder, not per file)"
  echo "$FOLDERS"
fi

# Where the change shows in the app, read from added lines over the whole change
# (even when PATCH is skipped), so "does the patch show the path?" is a list,
# not a judgment call. Client calls such as fetch('/api/..') are not places.
echo; echo "== SURFACE (where the change shows in the app; none = ask the user)"
ADDED=$(mine -p --format="" -- . ':!*package-lock.json' ':!*pnpm-lock.yaml' ':!*.lock' \
  | awk '/^\+\+\+ b\// {f=substr($0,7); next} /^\+/ && !/^\+\+\+/ {print f "\t" substr($0,2)}')
# One awk pass over all added lines: a per-line shell loop spawned several
# processes per line and took ~2 min on a 16k-line branch. BSD awk has no \b,
# so word boundaries are spelled out as (^|[^A-Za-z0-9_]).
SURFACE=$(echo "$ADDED" | awk -F'\t' -v q="'" '
  BEGIN {
    W = "[^A-Za-z0-9_]"
    route = "<Route(" W "|$)|(^|" W ")path[[:space:]]*[:=]|(^|" W ")(href|to)[[:space:]]*=|router\\.(push|replace|get|post|put|patch|delete)\\(|app\\.(get|post|put|patch|delete)\\(|navigate\\(|@(Get|Post|Put|Patch|Delete|Request)Mapping|@app\\.route\\("
    quoted = "[\"" q "`]/[A-Za-z0-9_:/.-]*"
    # The tag boundary excludes ">", or "<a>" would swallow its own ">" and run on to the next tag.
    label = "<(button|a|Link)([^A-Za-z0-9_>][^>]*)?>[^<{]+<|aria-label=\"[^\"]+\""
  }
  {
    f = $1; l = substr($0, length(f) + 2)
    # Route: the first quoted /path on a line that defines or links to one.
    if (l ~ route && match(l, quoted)) print "route: " substr(l, RSTART + 1, RLENGTH - 1) " (" f ")"
    # Labels: every button/link text or aria-label on the line, in order.
    s = l
    while (match(s, label)) {
      m = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
      if (m ~ /^aria-label=/) { sub(/^aria-label="/, "", m); sub(/"$/, "", m) }
      else { sub(/^<[^>]*>/, "", m); sub(/<$/, "", m) }
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", m)
      if (m != "") print "label: " m " (" f ")"
    }
  }')
if [ -n "$SURFACE" ]; then echo "$SURFACE" | sort -u; else echo "none"; fi

echo; echo "== PATCH (lockfiles left out)"
if [ ${#PATHS[@]} -eq 0 ] && [ "$CHANGED" -gt 5000 ]; then
  echo "SKIPPED: $CHANGED changed lines. Re-run with -- <paths> for the most impactful files."
  exit 0
fi
[ ${#PATHS[@]} -eq 0 ] && PATHS=(.)
mine -p --format="commit %h %s" -- "${PATHS[@]}" ':!*package-lock.json' ':!*pnpm-lock.yaml' ':!*.lock'
