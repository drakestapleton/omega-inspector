#!/bin/sh
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# install-hooks.sh -- Install omega-inspector pre-commit hook into local git repos.
# Usage: sh scripts/install-hooks.sh [repo_dir ...]
set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
HOOK_BIN="$HOME/.local/bin/omega-inspector-hook"
mkdir -p "$HOME/.local/bin"
install -m 755 "$ROOT/scripts/omega-inspector-hook.sh" "$HOOK_BIN"

MARKER="# omega-inspector-pre-commit-v1"

install_repo() {
  dir="$1"
  if [ ! -d "$dir/.git" ]; then
    echo "SKIP $dir (not a git checkout)"
    return 0
  fi
  hook="$dir/.git/hooks/pre-commit"
  mkdir -p "$dir/.git/hooks"
  if [ -f "$hook" ] && grep -q "$MARKER" "$hook"; then
    echo "OK   $dir (already installed)"
    return 0
  fi
  if [ -f "$hook" ]; then
    # Chain onto existing pre-commit hook cleanly
    printf '\n%s\nif [ -x "$HOME/.local/bin/omega-inspector-hook" ]; then\n  "$HOME/.local/bin/omega-inspector-hook" --staged || exit $?\nfi\n' "$MARKER" >> "$hook"
  else
    cat > "$hook" <<'EOF'
#!/bin/sh
set -eu
# omega-inspector-pre-commit-v1
if [ -x "$HOME/.local/bin/omega-inspector-hook" ]; then
  "$HOME/.local/bin/omega-inspector-hook" --staged || exit $?
fi
EOF
  fi
  chmod +x "$hook"
  echo "INST $dir -> $hook"
}

if [ "$#" -eq 0 ]; then
  for r in omega-inspector omega-fleet omega-verdant omega-helix omega-mv omega-harness; do
    install_repo "$HOME/workspace/$r"
  done
else
  for d in "$@"; do
    install_repo "$d"
  done
fi
