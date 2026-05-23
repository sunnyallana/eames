#!/usr/bin/env bash
# Installer for the humanize skill (macOS / Linux).
# Copies skill/ into ~/.claude/skills/humanize/ and optionally installs Node deps.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_DIR="$SCRIPT_DIR/skill"
TARGET_ROOT="$HOME/.claude/skills"
TARGET_DIR="$TARGET_ROOT/humanize"
BACKUP_ROOT="$HOME/.claude/skill-backups"

bold() { printf "\033[1m%s\033[0m\n" "$1"; }
green() { printf "\033[32m%s\033[0m\n" "$1"; }
yellow() { printf "\033[33m%s\033[0m\n" "$1"; }
red() { printf "\033[31m%s\033[0m\n" "$1" >&2; }

detect_os() {
  case "$(uname -s)" in
    Darwin) echo "macOS" ;;
    Linux) echo "Linux" ;;
    *) echo "Unknown ($(uname -s))" ;;
  esac
}

bold "Humanize skill installer"
echo "OS: $(detect_os)"
echo "Source: $SOURCE_DIR"
echo "Target: $TARGET_DIR"
echo

if [ ! -d "$SOURCE_DIR" ]; then
  red "ERROR: skill/ directory not found at $SOURCE_DIR"
  red "Run this script from the repo root."
  exit 1
fi

if [ ! -f "$SOURCE_DIR/SKILL.md" ]; then
  red "ERROR: skill/SKILL.md is missing. Repo looks incomplete."
  exit 1
fi

mkdir -p "$TARGET_ROOT"

if [ -d "$TARGET_DIR" ]; then
  yellow "A humanize skill is already installed at $TARGET_DIR"
  read -r -p "Overwrite? [y/N] " ans
  case "$ans" in
    [yY]|[yY][eE][sS])
      mkdir -p "$BACKUP_ROOT"
      backup="$BACKUP_ROOT/humanize.bak.$(date +%Y%m%d-%H%M%S)"
      mv "$TARGET_DIR" "$backup"
      yellow "Existing install moved to $backup"
      ;;
    *)
      red "Aborted."
      exit 1
      ;;
  esac
fi

mkdir -p "$TARGET_DIR"
cp -R "$SOURCE_DIR/." "$TARGET_DIR/"
green "Copied skill files to $TARGET_DIR"

if [ -d "$TARGET_DIR/scripts" ] && [ -f "$TARGET_DIR/scripts/package.json" ]; then
  if command -v npm >/dev/null 2>&1; then
    echo
    read -r -p "Install Node dependencies for the CLI scripts? [Y/n] " ans
    case "$ans" in
      [nN]|[nN][oO])
        yellow "Skipped npm install. Run it later with:"
        echo "  cd $TARGET_DIR/scripts && npm install"
        ;;
      *)
        (cd "$TARGET_DIR/scripts" && npm install)
        green "Node dependencies installed."
        ;;
    esac
  else
    yellow "Node/npm not found. The /humanize skill works without them."
    yellow "To use the analyze/transform CLI, install Node, then run:"
    echo "  cd $TARGET_DIR/scripts && npm install"
  fi
fi

PYTHON_CMD=""
if command -v python3 >/dev/null 2>&1; then
  PYTHON_CMD="python3"
elif command -v python >/dev/null 2>&1; then
  if python -c "import sys; sys.exit(0 if sys.version_info[0] >= 3 else 1)" 2>/dev/null; then
    PYTHON_CMD="python"
  fi
fi

if [ -n "$PYTHON_CMD" ] && [ -f "$TARGET_DIR/scripts/detect/requirements.txt" ]; then
  echo
  echo "Detection layer: open-source AI-text detectors (Zippy / RADAR / Binoculars)."
  echo "  Tier 1 (Zippy):      ~5MB,  CPU-only,            installs automatically below."
  echo "  Tier 2 (RADAR):      ~600MB once model downloads, CPU OK / GPU faster, optional."
  echo "  Tier 3 (Binoculars): ~14GB model download,        GPU required, optional."
  echo
  read -r -p "Install Tier 1 (Zippy)? [Y/n] " ans
  case "$ans" in
    [nN]|[nN][oO])
      yellow "Skipped Tier 1. To install later:"
      echo "  $PYTHON_CMD -m pip install thinkst-zippy"
      ;;
    *)
      "$PYTHON_CMD" -m pip install --user thinkst-zippy && \
        green "Tier 1 (Zippy) installed." || \
        red "pip install failed - retry manually or see scripts/detect/README.md"
      ;;
  esac
  echo
  yellow "Tier 2 (RADAR) - install with:"
  echo "  $PYTHON_CMD -m pip install transformers torch"
  yellow "Tier 3 (Binoculars) - install with:"
  echo "  $PYTHON_CMD -m pip install git+https://github.com/ahans30/Binoculars.git"
elif [ -f "$TARGET_DIR/scripts/detect/requirements.txt" ]; then
  echo
  yellow "Python 3 not found. /humanize will skip detection scoring."
  yellow "To enable later, install Python 3 then run:"
  echo "  python3 -m pip install thinkst-zippy"
fi

echo
green "Done."
echo
bold "Usage:"
echo "  In Claude Code, type:  /humanize"
echo "  CLI scan:              npx ts-node $TARGET_DIR/scripts/analyze.ts draft.txt"
echo "  CLI rewrite:           npx ts-node $TARGET_DIR/scripts/transform.ts draft.txt -o clean.txt"
echo "  CLI detect:            ${PYTHON_CMD:-python3} $TARGET_DIR/scripts/detect/detect.py draft.txt"
