#!/bin/bash
# Remove clean git worktrees of closed or superseded work packages (branches and commits stay in the repository).
# usage: prune_worktrees.sh [--apply] KEEP_NAME [KEEP_NAME ...]   (names = basenames under src/wt)
set -u
APPLY=0; [ "${1:-}" = "--apply" ] && { APPLY=1; shift; }
KEEP=" $* "
R=/opt/relion-opt-tools/testbed/src/relion
n=0; skipped=0
while read -r w b; do
  name=$(basename "$w")
  [ "$w" = "$R" ] && continue
  case "$KEEP" in *" $name "*) continue;; esac
  if [ -n "$(git -C "$w" status --porcelain 2>/dev/null)" ]; then echo "SKIP dirty: $name ($b)"; skipped=$((skipped+1)); continue; fi
  n=$((n+1))
  if [ $APPLY -eq 1 ]; then git -C "$R" worktree remove "$w" || echo "FAILED: $name"; else echo "would remove: $name ($b)"; fi
done < <(git -C "$R" worktree list --porcelain | awk '/^worktree /{w=$2} /^branch /{print w" "$2}')
[ $APPLY -eq 1 ] && git -C "$R" worktree prune
echo "worktrees $([ $APPLY -eq 1 ] && echo removed || echo to remove): $n, skipped dirty: $skipped"
