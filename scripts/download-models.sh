#!/usr/bin/env bash
# Download ComfyUI checkpoints + Piper voice files.
# Called automatically by setup-macos.sh, or run standalone to re-download.
#
# Models downloaded:
#   ComfyUI checkpoints:
#     • SDXL base 1.0         (stabilityai/stable-diffusion-xl-base-1.0)
#     • RealVisXL V4.0        (SG161222/RealVisXL_V4.0)
#   Piper TTS voices (auto-downloaded by the container on first boot):
#     • en_US-lessac-medium
#     • de_DE-thorsten-medium
set -euo pipefail

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
info() { echo -e "${GREEN}[models]${NC} $*"; }
warn() { echo -e "${YELLOW}[warn]${NC}  $*"; }

COMFYUI_DIR="${COMFYUI_DIR:-$HOME/ComfyUI}"
CKPT_DIR="$COMFYUI_DIR/models/checkpoints"
LORA_DIR="$COMFYUI_DIR/models/loras"
VAE_DIR="$COMFYUI_DIR/models/vae"

mkdir -p "$CKPT_DIR" "$LORA_DIR" "$VAE_DIR"

# ─────────────────────────────────────────────────────────────────────────────
# Resolve the HuggingFace CLI — newer versions renamed it from
# huggingface-cli → hf (the old name prints a deprecation error and exits 1)
# ─────────────────────────────────────────────────────────────────────────────
if command -v hf &>/dev/null; then
  HF_CLI="hf"
elif command -v huggingface-cli &>/dev/null && huggingface-cli --version &>/dev/null 2>&1; then
  HF_CLI="huggingface-cli"
else
  info "Installing huggingface_hub CLI (hf)..."
  if [ -f "$COMFYUI_DIR/venv/bin/pip" ]; then
    "$COMFYUI_DIR/venv/bin/pip" install "huggingface_hub[cli]" --quiet
    HF_CLI="$COMFYUI_DIR/venv/bin/hf"
  else
    pip install "huggingface_hub[cli]" --quiet
    HF_CLI="hf"
  fi
fi
info "Using HF CLI: $HF_CLI ($($HF_CLI --version 2>/dev/null | head -1))"

# ─────────────────────────────────────────────────────────────────────────────
# Helper: download a single file from HuggingFace if not already present
# Usage: hf_download <repo_id> <filename> <dest_dir>
# ─────────────────────────────────────────────────────────────────────────────
hf_download() {
  local repo="$1" filename="$2" dest="$3"
  local target="$dest/$filename"
  if [ -f "$target" ]; then
    info "Already exists: $filename — skipping"
    return
  fi
  info "Downloading $filename from $repo ..."
  "$HF_CLI" download "$repo" "$filename" --local-dir "$dest"
  info "Saved to $target"
}

# ─────────────────────────────────────────────────────────────────────────────
# Step 4a — SDXL base 1.0
# ─────────────────────────────────────────────────────────────────────────────
echo ""
info "━━ SDXL base 1.0 checkpoint ━━"
hf_download \
  "stabilityai/stable-diffusion-xl-base-1.0" \
  "sd_xl_base_1.0.safetensors" \
  "$CKPT_DIR"

# SDXL refiner (optional — improves fine detail, needs ~7 GB extra)
# Uncomment to download:
# hf_download \
#   "stabilityai/stable-diffusion-xl-refiner-1.0" \
#   "sd_xl_refiner_1.0.safetensors" \
#   "$CKPT_DIR"

# ─────────────────────────────────────────────────────────────────────────────
# Step 4b — RealVisXL V4.0 (photorealism fine-tune of SDXL)
# ─────────────────────────────────────────────────────────────────────────────
echo ""
info "━━ RealVisXL V4.0 checkpoint ━━"
hf_download \
  "SG161222/RealVisXL_V4.0" \
  "RealVisXL_V4.0.safetensors" \
  "$CKPT_DIR"

# ─────────────────────────────────────────────────────────────────────────────
# Step 4c — SDXL VAE (fp16 fix — prevents NaN artefacts)
# ─────────────────────────────────────────────────────────────────────────────
echo ""
info "━━ SDXL VAE (fp16 fix) ━━"
hf_download \
  "madebyollin/sdxl-vae-fp16-fix" \
  "sdxl_vae.safetensors" \
  "$VAE_DIR"

# ─────────────────────────────────────────────────────────────────────────────
# Step 7a — Piper TTS voice models
# The Docker container (lscr.io/linuxserver/piper) auto-downloads the voice set
# in PIPER_VOICE on first boot — no manual download needed. These notes are for
# reference; pre-downloading speeds up the first container start.
# ─────────────────────────────────────────────────────────────────────────────
echo ""
info "━━ Piper TTS voice files ━━"
PIPER_VOICES_DIR="${PIPER_VOICES_DIR:-$HOME/.local/share/piper-voices}"
mkdir -p "$PIPER_VOICES_DIR"

# Voices are stored as <lang>/<lang_COUNTRY>/<name>/<quality>/<files>
# Download both English and German so switching is instant (no container pull)
VOICES=(
  "en/en_US/lessac/medium/en_US-lessac-medium.onnx"
  "en/en_US/lessac/medium/en_US-lessac-medium.onnx.json"
  "de/de_DE/thorsten/medium/de_DE-thorsten-medium.onnx"
  "de/de_DE/thorsten/medium/de_DE-thorsten-medium.onnx.json"
)

for voice_path in "${VOICES[@]}"; do
  voice_file="${PIPER_VOICES_DIR}/${voice_path}"
  if [ -f "$voice_file" ]; then
    info "Already exists: $voice_path"
    continue
  fi
  mkdir -p "$(dirname "$voice_file")"
  info "Downloading voice file: $voice_path ..."
  "$HF_CLI" download rhasspy/piper-voices \
    "$voice_path" \
    --local-dir "$PIPER_VOICES_DIR"
done

# ─────────────────────────────────────────────────────────────────────────────
echo ""
echo -e "${GREEN}━━ Download complete ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""
echo "  ComfyUI checkpoints:"
ls -lh "$CKPT_DIR"/*.safetensors 2>/dev/null | awk '{print "    "$NF, $5}' || echo "    (none)"
echo ""
echo "  ComfyUI VAE:"
ls -lh "$VAE_DIR"/*.safetensors 2>/dev/null | awk '{print "    "$NF, $5}' || echo "    (none)"
echo ""
echo "  Piper voices:"
find "$PIPER_VOICES_DIR" -name "*.onnx" 2>/dev/null | sed 's|.*/||' | sort | sed 's/^/    /' || echo "    (none)"
echo ""
