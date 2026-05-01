#!/usr/bin/env bash
# One-shot setup for all native macOS services.
# Run this ONCE before docker compose up.
#
# Steps:
#   1. Install Ollama (brew)
#   2. Pull LLM models (qwen2.5:7b + vision)
#   3. Install ComfyUI (Python venv, pip, MPS backend)
#   4. Download SDXL + RealVisXL checkpoints  →  see download-models.sh
#   5-7. docker-compose / Open WebUI / voice  →  automated via .env + compose
#
# Usage:  ./scripts/setup-macos.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; BOLD='\033[1m'; NC='\033[0m'
info()  { echo -e "${GREEN}[setup]${NC} $*"; }
warn()  { echo -e "${YELLOW}[warn]${NC}  $*"; }
error() { echo -e "${RED}[error]${NC} $*"; exit 1; }
step()  { echo -e "\n${BOLD}━━ Step $* ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"; }

# ─────────────────────────────────────────────────────────────────────────────
step "0 — Homebrew"
# ─────────────────────────────────────────────────────────────────────────────
if ! command -v brew &>/dev/null; then
  warn "Homebrew not found — installing..."
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  # Apple Silicon shell profile fixup
  if [[ "$(uname -m)" == "arm64" ]]; then
    echo 'eval "$(/opt/homebrew/bin/brew shellenv)"' >> "$HOME/.zprofile"
    eval "$(/opt/homebrew/bin/brew shellenv)"
  fi
fi
info "Homebrew $(brew --version | head -1)"

# ─────────────────────────────────────────────────────────────────────────────
step "1 — Install Ollama (Metal-accelerated)"
# ─────────────────────────────────────────────────────────────────────────────
if command -v ollama &>/dev/null; then
  info "Ollama already installed: $(ollama --version)"
else
  info "Installing Ollama via Homebrew..."
  brew install ollama
fi

# Ensure the daemon is running as a background brew service
if ! pgrep -x ollama &>/dev/null; then
  info "Starting Ollama service..."
  brew services start ollama
  # Give it a moment to bind the port
  for i in {1..10}; do
    curl -sf http://localhost:11434/api/tags &>/dev/null && break
    sleep 2
  done
fi
curl -sf http://localhost:11434/api/tags &>/dev/null \
  || error "Ollama is not reachable at :11434. Check: brew services list"
info "Ollama running at http://localhost:11434"

# ─────────────────────────────────────────────────────────────────────────────
step "2 — Pull LLM models"
# ─────────────────────────────────────────────────────────────────────────────
# Default set — edit to taste. Qwen 2.5 7B is a strong multilingual baseline.
MODELS=(
  "qwen2.5:7b"          # multilingual chat (EN + DE + more)
  "qwen2.5:3b"          # lighter fallback for RAM-constrained Macs
  "llava:13b"           # vision / image understanding (pairs with ComfyUI)
  "nomic-embed-text"    # local embeddings for RAG inside Open WebUI
)

for model in "${MODELS[@]}"; do
  if ollama list 2>/dev/null | grep -q "^${model%:*}"; then
    info "Already have: $model"
  else
    info "Pulling $model ..."
    ollama pull "$model"
  fi
done

echo ""
info "Installed models:"
ollama list

# ─────────────────────────────────────────────────────────────────────────────
step "3 — Install ComfyUI (MPS / Metal backend)"
# ─────────────────────────────────────────────────────────────────────────────
COMFYUI_DIR="$HOME/ComfyUI"

# Python 3.11: best MPS compatibility as of 2025
if ! command -v python3.11 &>/dev/null; then
  info "Installing Python 3.11..."
  brew install python@3.11
fi
PYTHON="$(brew --prefix)/bin/python3.11"

if [ -d "$COMFYUI_DIR" ]; then
  info "ComfyUI already exists at $COMFYUI_DIR — pulling latest..."
  git -C "$COMFYUI_DIR" pull --ff-only 2>/dev/null || warn "git pull skipped (local changes?)"
else
  info "Cloning ComfyUI..."
  git clone https://github.com/comfyanonymous/ComfyUI.git "$COMFYUI_DIR"
fi

if [ ! -d "$COMFYUI_DIR/venv" ]; then
  info "Creating Python venv..."
  "$PYTHON" -m venv "$COMFYUI_DIR/venv"
fi

info "Installing/updating Python dependencies (MPS-enabled torch)..."
# shellcheck disable=SC1091
source "$COMFYUI_DIR/venv/bin/activate"
pip install --upgrade pip --quiet

# PyTorch with MPS support (Apple Silicon GPU acceleration)
pip install torch torchvision torchaudio --quiet

# ComfyUI requirements
pip install -r "$COMFYUI_DIR/requirements.txt" --quiet
deactivate

# Write a self-contained launch script
cat > "$COMFYUI_DIR/launch.sh" <<'LAUNCH'
#!/usr/bin/env bash
# Start ComfyUI on :8188 (MPS acceleration, accessible from Docker via host.docker.internal)
cd "$(dirname "$0")"
source venv/bin/activate
python main.py --listen 0.0.0.0 --port 8188 "$@"
LAUNCH
chmod +x "$COMFYUI_DIR/launch.sh"

info "ComfyUI installed at $COMFYUI_DIR"

# ─────────────────────────────────────────────────────────────────────────────
step "4 — Download image-generation models"
# ─────────────────────────────────────────────────────────────────────────────
info "Running model downloader..."
"$ROOT/scripts/download-models.sh"

# ─────────────────────────────────────────────────────────────────────────────
step "5-7 — Prepare Docker environment"
# ─────────────────────────────────────────────────────────────────────────────
if [ ! -f "$ROOT/.env" ]; then
  cp "$ROOT/.env.example" "$ROOT/.env"
  # Auto-generate a secure secret key
  SECRET=$(openssl rand -hex 32)
  if [[ "$OSTYPE" == "darwin"* ]]; then
    sed -i '' "s/change-me-to-a-random-32-char-secret/$SECRET/" "$ROOT/.env"
  else
    sed -i "s/change-me-to-a-random-32-char-secret/$SECRET/" "$ROOT/.env"
  fi
  info "Created .env with auto-generated WEBUI_SECRET_KEY"
else
  info ".env already exists"
fi

# ─────────────────────────────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}${BOLD}  Setup complete!${NC}"
echo -e "${GREEN}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo "  Native services:"
echo "    Ollama   http://localhost:11434  (running)"
echo "    ComfyUI  $COMFYUI_DIR/launch.sh  (start manually)"
echo ""
echo "  Next steps:"
echo "    1. Start ComfyUI:          $COMFYUI_DIR/launch.sh"
echo "    2. Start Docker stack:     $ROOT/scripts/start.sh"
echo ""
echo "  Voice defaults (edit .env to change):"
echo "    Whisper STT:  \$WHISPER_MODEL=base"
echo "    Piper TTS EN: en_US-lessac-medium"
echo "    Piper TTS DE: de_DE-thorsten-medium"
echo "    Switch voice: $ROOT/scripts/switch-voice.sh"
echo ""
