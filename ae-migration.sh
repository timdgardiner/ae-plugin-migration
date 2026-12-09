#!/bin/bash
# ae-migration.sh
# Copy third-party plug-ins, scripts and presets from one After Effects
# installation to another (macOS). Only adds items the destination is missing;
# never overwrites or deletes anything.
#
# Installs are found by the year in their folder name. Beta builds, such as
# "Adobe After Effects (Beta)", have no year, so pass them with --from PATH
# or --to PATH.
#
# Usage:
#   ./ae-migration.sh                    # auto: second-newest -> newest, preview only
#   ./ae-migration.sh --apply            # auto, and actually copy
#   ./ae-migration.sh --from 2026 --to 2027 --apply
#   ./ae-migration.sh --from "/Applications/Adobe After Effects 2025" --to 2027
#
# Options:
#   --from YEAR|PATH   Source installation (default: second-newest found)
#   --to   YEAR|PATH   Destination installation (default: newest found)
#   --apply            Perform the copy (otherwise it only lists what would be copied)
#   --no-presets       Skip the Presets folder
#   --exclude PATTERN  Extra path to skip, relative to the AE folder, e.g.
#                      "Plug-ins/Effects/SomePlugin" (can be repeated)
#   -h, --help         Show this help

set -u

APPS_DIR="/Applications"
FROM=""
TO=""
APPLY=0
AREAS=("Plug-ins" "Scripts" "Presets")

# Folders that ship with After Effects itself. Adobe sometimes renames or drops
# files in these between versions, so old copies must not be carried forward.
EXCLUDES=(
  "Plug-ins/(AdobePSL)"
  "Plug-ins/Cineware by Maxon"
  "Plug-ins/Extensions"
  "Plug-ins/Keyframe"
  "Plug-ins/Effects/mochaAE"
  "Scripts/(support)"
  "Scripts/(instructional)"
)

# Bundles are copied whole and never merged into.
is_bundle() {
  case "$1" in
    *.plugin|*.bundle|*.app|*.framework|*.aex|*.component) return 0 ;;
  esac
  return 1
}

usage() { sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

while [ $# -gt 0 ]; do
  case "$1" in
    --from|--to|--exclude|--apps-dir)
      if [ $# -lt 2 ]; then echo "$1 needs a value." >&2; exit 1; fi ;;
  esac
  case "$1" in
    --from) FROM="${2:-}"; shift 2 ;;
    --to) TO="${2:-}"; shift 2 ;;
    --apply) APPLY=1; shift ;;
    --no-presets) AREAS=("Plug-ins" "Scripts"); shift ;;
    --exclude) EXCLUDES+=("${2:-}"); shift 2 ;;
    --apps-dir) APPS_DIR="${2:-}"; shift 2 ;;   # for testing
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

# --- Find installations --------------------------------------------------------
INSTALLS=()
while IFS= read -r d; do
  INSTALLS+=("$d")
done < <(
  for d in "$APPS_DIR"/Adobe\ After\ Effects*; do
    [ -d "$d/Plug-ins" ] || continue
    y=$(basename "$d" | grep -oE '20[0-9]{2}' | head -1)
    [ -n "$y" ] && printf '%s\t%s\n' "$y" "$d"
  done | sort -n | cut -f2-
)

resolve() {  # YEAR or PATH -> install path
  local v="$1" d
  # A four-digit year is always looked up among the installations found,
  # never taken as a folder in the current directory.
  if printf '%s' "$v" | grep -qE '^20[0-9]{2}$'; then
    for d in "${INSTALLS[@]+"${INSTALLS[@]}"}"; do
      [ "$(basename "$d" | grep -oE '20[0-9]{2}' | head -1)" = "$v" ] && { echo "$d"; return; }
    done
    echo ""; return
  fi
  if [ -d "$v" ]; then echo "${v%/}"; return; fi
  echo ""
}

n=${#INSTALLS[@]}
echo "After Effects installations found:"
if [ "$n" -eq 0 ]; then echo "  (none in $APPS_DIR)"; else printf '  %s\n' "${INSTALLS[@]}"; fi
echo

if [ -n "$FROM" ]; then SRC=$(resolve "$FROM"); else
  [ "$n" -ge 2 ] && SRC="${INSTALLS[$((n-2))]}" || SRC=""; fi
if [ -n "$TO" ]; then DST=$(resolve "$TO"); else
  [ "$n" -ge 1 ] && DST="${INSTALLS[$((n-1))]}" || DST=""; fi

if [ -z "$SRC" ] || [ ! -d "$SRC" ]; then echo "Couldn't find the source installation. Use --from YEAR (e.g. 2026) or --from PATH." >&2; exit 1; fi
if [ -z "$DST" ] || [ ! -d "$DST" ]; then echo "Couldn't find the destination installation. Use --to YEAR (e.g. 2027) or --to PATH." >&2; exit 1; fi
if [ "$SRC" = "$DST" ]; then echo "Source and destination are the same folder." >&2; exit 1; fi

echo "From: $SRC"
echo "To:   $DST"
echo

# --- Work out what's missing ----------------------------------------------------
MISSING=()

is_excluded() {
  local rel="$1" e
  for e in "${EXCLUDES[@]}"; do
    [ -z "$e" ] && continue
    [ "$rel" = "$e" ] && return 0
    case "$rel" in "$e"/*) return 0 ;; esac
  done
  return 1
}

has_excluded_below() {  # true if an exclusion lies inside folder REL
  local rel="$1" e
  for e in "${EXCLUDES[@]}"; do
    case "$e" in "$rel"/*) return 0 ;; esac
  done
  return 1
}

walk() {  # walk REL  (REL is a source folder; it may be missing from the destination)
  local rel="$1" entry name child
  for entry in "$SRC/$rel"/* "$SRC/$rel"/.[!.]*; do
    [ -e "$entry" ] || [ -L "$entry" ] || continue
    name=$(basename "$entry")
    case "$name" in .DS_Store|Icon$'\r'|._*) continue ;; esac
    child="$rel/$name"
    is_excluded "$child" && continue
    if [ ! -e "$DST/$child" ] && [ ! -L "$DST/$child" ]; then
      # A missing folder is copied whole, unless something inside it is
      # excluded: then its contents are checked one by one instead.
      if [ -d "$entry" ] && [ ! -L "$entry" ] && ! is_bundle "$name" && has_excluded_below "$child"; then
        walk "$child"
      else
        MISSING+=("$child")
      fi
    elif [ -d "$entry" ] && [ ! -L "$entry" ] && ! is_bundle "$name"; then
      walk "$child"
    fi
  done
}

for area in "${AREAS[@]}"; do
  [ -d "$SRC/$area" ] || continue
  walk "$area"
done

if [ ${#MISSING[@]} -eq 0 ]; then
  echo "Nothing to copy: the destination already has everything."
  exit 0
fi

echo "Items to copy (${#MISSING[@]}):"
current=""
for m in "${MISSING[@]}"; do
  top="${m%%/*}"
  if [ "$top" != "$current" ]; then echo "  $top"; current="$top"; fi
  echo "    ${m#*/}"
done
echo

if [ "$APPLY" -ne 1 ]; then
  echo "Preview only. Run again with --apply to copy these items."
  exit 0
fi

# --- Copy -------------------------------------------------------------------------
if pgrep -fq "After Effects.app/Contents/MacOS" 2>/dev/null; then
  echo "After Effects is running. Quit it first, then run this again." >&2
  exit 1
fi

# Check the folder each item will land in, not just the top-level ones:
# subfolders such as Plug-ins/Effects are often owned by root.
SUDO=""
need_sudo=0
for m in "${MISSING[@]}"; do
  p=$(dirname "$DST/$m")
  while [ ! -e "$p" ]; do p=$(dirname "$p"); done   # nearest folder that exists
  if [ ! -w "$p" ]; then need_sudo=1; break; fi
done
if [ "$need_sudo" -eq 1 ]; then
  echo "The destination is protected, so you'll be asked for your Mac password."
  SUDO="sudo"
  sudo -v || exit 1
fi

copy_item() {  # copy_item SRC_PATH DST_PATH
  if command -v ditto >/dev/null 2>&1; then
    $SUDO ditto "$1" "$2"
  else
    $SUDO mkdir -p "$(dirname "$2")" && $SUDO cp -Rp "$1" "$2"
  fi
}

ok=0; failed=0
for m in "${MISSING[@]}"; do
  if copy_item "$SRC/$m" "$DST/$m"; then
    ok=$((ok+1)); echo "  copied  $m"
  else
    failed=$((failed+1)); echo "  FAILED  $m" >&2
  fi
done

echo
echo "Done: $ok copied, $failed failed."
echo "Some plug-ins may need reinstalling or re-activating for the new version"
echo "(for example Red Giant/Trapcode through the Maxon App)."
[ "$failed" -eq 0 ]
