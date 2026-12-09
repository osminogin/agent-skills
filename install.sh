#!/usr/bin/env bash
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/skills"

declare -A TARGETS=(
  [shared]="$HOME/.agents/skills"
  [claude]="$HOME/.claude/skills"
  [antigravity]="$HOME/.gemini/config/skills"
)

usage() { echo "usage: $0 [-t shared,claude,antigravity] [-d] [skill ...]" >&2; exit "${1:-1}"; }

targets=(shared claude antigravity); remove=0
while getopts "t:dh" o; do
  case $o in
    t) IFS=, read -ra targets <<<"$OPTARG" ;;
    d) remove=1 ;;
    h) usage 0 ;;
    *) usage 1 ;;
  esac
done
shift $((OPTIND - 1))

if (($#)); then
  skills=("$@")
elif [[ -d "$SRC" ]]; then
  mapfile -t skills < <(find "$SRC" -mindepth 2 -maxdepth 2 -name SKILL.md -printf '%h\n' | xargs -r -n1 basename | sort)
else
  skills=()
fi

for t in "${targets[@]}"; do
  dest="${TARGETS[$t]:?unknown target: $t}"
  if ((remove)); then
    [[ -d "$dest" ]] || continue
  else
    mkdir -p "$dest"
  fi
  for s in "${skills[@]}"; do
    link="$dest/$s"
    if ((remove)); then
      if [[ -L $link && $(readlink "$link") == "$SRC/$s" ]]; then rm "$link"; echo "- $t/$s"; fi
    else
      [[ -f "$SRC/$s/SKILL.md" ]] || { echo "skip $s: no SKILL.md" >&2; continue; }
      if [[ -e $link && ! -L $link ]]; then echo "! $link is a real dir, skipped" >&2; continue; fi
      ln -sfn "$SRC/$s" "$link"; echo "+ $t/$s"
    fi
  done
  ((remove)) || find "$dest" -maxdepth 1 -xtype l -lname "$SRC/*" -delete   # clean up removed skills
done
