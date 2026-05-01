#!/usr/bin/env bash
# Start the full local-GPT stack in dependency order.
#
# Usage:
#   ./scripts/start.sh              # Open WebUI + Piper TTS
#   ./scripts/start.sh --with-nginx # + Nginx reverse proxy on :80
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
info()  { echo -e "${GREEN}[start]${NC}  $*"; }
warn()  { echo -e "${YELLOW}[warn]${NC}   $*"; }
error() { echo -e "${RED}[error]${NC}  $*"; exit 1; }

# ── Pre-flight: .env ──────────────────────────────────────────────────────────
if [ ! -f "$ROOT/.env" ]; then
  warn ".env not found — run setup-macos.sh first (it auto-generates the secret key)"
  error "Missing $ROOT/.env"
fi

# Sanity-check secret key hasn't been left as the placeholder
if grep -q "change-me-to-a-random-32-char-secret" "$ROOT/.env"; then
  error "WEBUI_SECRET_KEY is still the placeholder. Edit .env or re-run setup-macos.sh."
fi

# Load .env values into current shell for display purposes
set -o allexport
# shellcheck disable=SC1091
source "$ROOT/.env"
set +o allexport

# ── Pre-flight: Step 1 — Ollama ───────────────────────────────────────────────
info "Checking Ollama (native, :11434)..."
if ! curl -sf http://localhost:11434/api/tags &>/dev/null; then
  warn "Ollama not running — starting via brew services..."
  brew services start ollama
  for i in {1..10}; do
    curl -sf http://localhost:11434/api/tags &>/dev/null && break
    sleep 2
  done
  curl -sf http://localhost:11434/api/tags &>/dev/null \
    || error "Ollama failed to start. Check: brew services list"
fi
MODELS_LOADED=$(ollama list 2>/dev/null | tail -n +2 | awk '{print $1}' | tr '\n' ' ')
if [ -z "$MODELS_LOADED" ]; then
  warn "No Ollama models found — pull at least one: ollama pull qwen2.5:7b"
fi
info "Ollama OK  →  models: ${MODELS_LOADED:-none}"

# ── Pre-flight: Step 2 — ComfyUI ─────────────────────────────────────────────
if curl -sf http://localhost:8188/system_stats &>/dev/null; then
  info "ComfyUI OK  →  :8188"
else
  warn "ComfyUI is NOT running on :8188"
  warn "  Start it: $HOME/ComfyUI/launch.sh"
  if [ "${ENABLE_IMAGE_GENERATION:-true}" = "true" ]; then
    warn "  Or set ENABLE_IMAGE_GENERATION=false in .env to suppress this warning"
  fi
fi

# ── Show voice/STT config ─────────────────────────────────────────────────────
info "Whisper STT model : ${WHISPER_MODEL:-base}"
info "Piper TTS voice   : ${PIPER_VOICE:-en_US-lessac-medium}"

# ── Docker Compose ────────────────────────────────────────────────────────────
cd "$ROOT"
PROFILES=()
if [ "${1:-}" = "--with-nginx" ]; then
  PROFILES=("--profile" "with-nginx")
  info "Nginx profile enabled  →  :80"
fi

info "Starting Docker services  (Piper → Open WebUI)..."
docker compose "${PROFILES[@]}" --env-file .env up -d

# ── Wait for Open WebUI to become healthy ─────────────────────────────────────
info "Waiting for Open WebUI to become ready (up to 2 min)..."
for i in $(seq 1 24); do
  if curl -sf http://localhost:3000/health &>/dev/null; then
    break
  fi
  printf "  [%d/24] waiting...\r" "$i"
  sleep 5
done
echo ""

if ! curl -sf http://localhost:3000/health &>/dev/null; then
  warn "Open WebUI did not become healthy in time."
  warn "Check logs:  docker compose logs -f open-webui"
fi

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}  Local GPT stack is up${NC}"
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo "  Open WebUI    →  http://localhost:3000"
echo "  Piper TTS     →  :5001  (voice: ${PIPER_VOICE:-en_US-lessac-medium})"
echo "  Ollama        →  http://localhost:11434  (${MODELS_LOADED:-no models})"
if curl -sf http://localhost:8188/system_stats &>/dev/null; then
  echo "  ComfyUI       →  http://localhost:8188  (running)"
else
  echo "  ComfyUI       →  not running (start $HOME/ComfyUI/launch.sh)"
fi
if [ "${1:-}" = "--with-nginx" ]; then
  echo "  Nginx         →  http://localhost:80"
fi
echo ""
echo "  Switch voice:   ./scripts/switch-voice.sh [en|de|en-f|de-f]"
echo "  Logs:           docker compose logs -f"
echo "  Stop:           docker compose down"
echo ""
