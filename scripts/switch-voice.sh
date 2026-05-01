#!/usr/bin/env bash
# Switch Piper TTS voice without rebuilding the stack.
# Edits PIPER_VOICE in .env and hot-restarts the piper container.
#
# Usage:
#   ./scripts/switch-voice.sh              # interactive picker
#   ./scripts/switch-voice.sh en           # English (en_US-lessac-medium)
#   ./scripts/switch-voice.sh de           # German  (de_DE-thorsten-medium)
#   ./scripts/switch-voice.sh <voice-name> # any Piper voice name
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="$ROOT/.env"
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
info() { echo -e "${GREEN}[voice]${NC} $*"; }
warn() { echo -e "${YELLOW}[warn]${NC}  $*"; }

[ -f "$ENV_FILE" ] || { warn ".env not found — run setup-macos.sh first"; exit 1; }

# ── Map shorthand → full voice name ──────────────────────────────────────────
declare -A VOICE_MAP=(
  ["en"]="en_US-lessac-medium"
  ["en-f"]="en_US-jenny-dioco-medium"      # female EN alternative
  ["en-m"]="en_US-lessac-medium"           # male EN
  ["de"]="de_DE-thorsten-medium"
  ["de-f"]="de_DE-kerstin-low"             # female DE alternative
  ["de-m"]="de_DE-thorsten-medium"         # male DE
)

if [ $# -eq 0 ]; then
  echo ""
  echo "  Available shorthands:"
  for k in "${!VOICE_MAP[@]}"; do
    printf "    %-8s → %s\n" "$k" "${VOICE_MAP[$k]}"
  done | sort
  echo ""
  echo "  Or pass any full Piper voice name."
  echo "  Browse voices: https://rhasspy.github.io/piper-samples/"
  echo ""
  printf "  Choose voice [en]: "
  read -r choice
  choice="${choice:-en}"
else
  choice="$1"
fi

# Resolve shorthand or use as-is
VOICE="${VOICE_MAP[$choice]:-$choice}"

info "Switching to voice: $VOICE"

# Update .env in-place
if [[ "$OSTYPE" == "darwin"* ]]; then
  sed -i '' "s|^PIPER_VOICE=.*|PIPER_VOICE=${VOICE}|" "$ENV_FILE"
else
  sed -i "s|^PIPER_VOICE=.*|PIPER_VOICE=${VOICE}|" "$ENV_FILE"
fi

# Restart piper container if it is running
if docker compose -f "$ROOT/docker-compose.yml" ps piper 2>/dev/null | grep -q "running"; then
  info "Restarting piper container..."
  docker compose -f "$ROOT/docker-compose.yml" --env-file "$ENV_FILE" \
    up -d --force-recreate piper
  info "Voice switched. Open WebUI will use the new voice on the next TTS request."
else
  info "Piper is not running — voice will apply on next 'start.sh'."
fi
