# local-mygpt

A fully local, private ChatGPT alternative running on your own machine. No data leaves your computer.

```
macOS Host
├── Ollama  :11434   — LLM inference (Metal GPU acceleration)
└── ComfyUI :8188    — Image generation (Metal GPU acceleration)

Docker
├── Open WebUI  :3000  — Chat interface (like ChatGPT)
└── Piper TTS   :5001  — Voice output (German + English)
```

**What you get:**
- Chat with local LLMs (Qwen 2.5, LLaMA, etc.)
- Generate images from text prompts (SDXL, RealVisXL)
- Voice output in English and German
- Speech-to-text via Whisper
- RAG (upload documents, ask questions about them)
- 100% offline after setup

---

## Requirements

| | Minimum | Recommended |
|---|---|---|
| **OS** | macOS 13+ | macOS 14+ (Apple Silicon) |
| **RAM** | 16 GB | 32 GB |
| **Disk** | 30 GB free | 60 GB free |
| **GPU** | Any Apple Silicon | M2 Pro / M3 or better |

> **Intel Mac / Linux / Windows?** Ollama and ComfyUI run on all platforms, but the setup script is macOS-only. See [Other platforms](#other-platforms) below.

**Software required before you start:**
- [Docker Desktop](https://www.docker.com/products/docker-desktop/) (free)
- [Git](https://git-scm.com/) (`xcode-select --install` on macOS)
- [Homebrew](https://brew.sh/) (the setup script installs it if missing)

---

## Quick start

```bash
# 1. Clone
git clone <your-repo-url> local-mygpt
cd local-mygpt

# 2. Run the one-shot setup (installs Ollama, ComfyUI, pulls models)
./scripts/setup-macos.sh

# 3. Start ComfyUI in a separate terminal (for image generation)
~/ComfyUI/launch.sh

# 4. Start the Docker stack
./scripts/start.sh

# 5. Open the chat interface
open http://localhost:3000
```

First visit: create an account — the first account becomes the admin.

---

## What the setup script does

`setup-macos.sh` runs all 7 steps automatically:

| Step | What happens |
|---|---|
| 1 | Installs Ollama via Homebrew, starts the Metal-accelerated daemon |
| 2 | Pulls LLM models: `qwen2.5:7b`, `qwen2.5:3b`, `llava:13b`, `nomic-embed-text` |
| 3 | Clones ComfyUI, creates a Python 3.11 venv, installs PyTorch with MPS backend |
| 4 | Downloads SDXL base 1.0, RealVisXL V4.0, and SDXL VAE via HuggingFace (~14 GB) |
| 5–6 | Creates `.env` with an auto-generated secret key, wires Ollama + ComfyUI URLs |
| 7 | Configures Whisper STT (`base` model) and Piper TTS (`en_US-lessac-medium`) |

The image downloads in step 4 run in the background — you can start chatting with the LLM while they finish.

---

## Models included

### LLM (chat)

| Model | Size | Good for |
|---|---|---|
| `qwen2.5:7b` | 4.7 GB | Main chat model — multilingual (EN, DE, +30 more), fast on Apple Silicon |
| `qwen2.5:3b` | 1.9 GB | Lighter fallback for 16 GB RAM Macs |
| `llava:13b` | 8.0 GB | Vision — describe images, read screenshots |
| `nomic-embed-text` | 274 MB | Embeddings for RAG (document Q&A) |

Switch models anytime from the Open WebUI dropdown. Pull more models with:

```bash
ollama pull mistral
ollama pull gemma3:12b
ollama pull phi4
```

Browse all available models at [ollama.com/library](https://ollama.com/library).

### Image generation (ComfyUI)

| Model | Size | Good for |
|---|---|---|
| SDXL base 1.0 | 6.9 GB | General-purpose high-quality images |
| RealVisXL V4.0 | 6.6 GB | Photorealistic portraits and scenes |
| SDXL VAE (fp16 fix) | 335 MB | Colour correction (always used with both above) |

---

## Voice configuration

### Whisper STT (speech-to-text)

Controls how accurately your microphone input is transcribed. Set in `.env`:

```bash
WHISPER_MODEL=base      # default — fast, good English
WHISPER_MODEL=medium    # better for German or accented speech (~750 MB)
WHISPER_MODEL=large-v3  # best accuracy, needs 8 GB+ RAM (~3 GB)
```

Restart Open WebUI after changing: `docker compose restart open-webui`

### Piper TTS (text-to-speech)

Switch voice without rebuilding:

```bash
./scripts/switch-voice.sh en    # English male   (en_US-lessac-medium)
./scripts/switch-voice.sh en-f  # English female (en_US-jenny-dioco-medium)
./scripts/switch-voice.sh de    # German male    (de_DE-thorsten-medium)
./scripts/switch-voice.sh de-f  # German female  (de_DE-kerstin-low)
```

Browse all 30+ available voices with audio samples at [rhasspy.github.io/piper-samples](https://rhasspy.github.io/piper-samples/).

---

## Daily usage

```bash
# Start everything
./scripts/start.sh

# With Nginx on port 80 (access via http://localhost)
./scripts/start.sh --with-nginx

# Stop
docker compose down

# View logs
docker compose logs -f
docker compose logs -f open-webui   # just Open WebUI
docker compose logs -f piper        # just Piper TTS

# Pull a new LLM
ollama pull <model-name>

# Switch voice
./scripts/switch-voice.sh de

# Re-download models (if something failed)
./scripts/download-models.sh
```

---

## Project structure

```
local-mygpt/
├── docker-compose.yml        # Open WebUI + Piper TTS services
├── .env.example              # All configuration options with comments
├── nginx/
│   └── nginx.conf            # Optional reverse proxy config
└── scripts/
    ├── setup-macos.sh        # One-shot setup (run once)
    ├── start.sh              # Start the full stack
    ├── download-models.sh    # Download ComfyUI + Piper models
    └── switch-voice.sh       # Hot-swap Piper TTS voice
```

---

## Configuration reference

Copy `.env.example` to `.env` and edit as needed.

| Variable | Default | Description |
|---|---|---|
| `WEBUI_SECRET_KEY` | *(auto-generated)* | Session encryption secret — keep private |
| `WHISPER_MODEL` | `base` | Whisper STT model size |
| `PIPER_VOICE` | `en_US-lessac-medium` | Active TTS voice |
| `ENABLE_IMAGE_GENERATION` | `true` | Set `false` if not using ComfyUI |
| `WEBUI_URL` | `http://localhost:3000` | Public URL for share links |
| `TZ` | `America/Los_Angeles` | Container timezone |

---

## Other platforms

The Docker services (Open WebUI + Piper) work on any OS. Only the setup script is macOS-specific.

**Linux:**
```bash
# Install Ollama
curl -fsSL https://ollama.com/install.sh | sh

# Pull models
ollama pull qwen2.5:7b

# Install ComfyUI — follow the official guide:
# https://github.com/comfyanonymous/ComfyUI

# Then start Docker services normally
cp .env.example .env
# edit .env — set WEBUI_SECRET_KEY
docker compose up -d
```

**Windows (WSL2 + Docker Desktop):**
- Install [Ollama for Windows](https://ollama.com/download/windows)
- Install [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- Run `ollama pull qwen2.5:7b` in PowerShell
- In WSL2: `cp .env.example .env` → edit `.env` → `docker compose up -d`

**GPU support on Linux/Windows:**
- NVIDIA: add `deploy.resources.reservations.devices` to `open-webui` in `docker-compose.yml`
- AMD: use ROCm build of PyTorch for ComfyUI

---

## Troubleshooting

**Open WebUI can't reach Ollama**
```bash
# Check Ollama is running
curl http://localhost:11434/api/tags

# Restart it
brew services restart ollama        # macOS
sudo systemctl restart ollama       # Linux
```

**No models appear in the dropdown**
```bash
ollama list                          # see what's installed
ollama pull qwen2.5:7b              # pull at least one
```

**Image generation not working**
```bash
# Make sure ComfyUI is running
curl http://localhost:8188/system_stats

# Check checkpoints exist
ls ~/ComfyUI/models/checkpoints/

# Or disable image gen if you don't need it
echo "ENABLE_IMAGE_GENERATION=false" >> .env
docker compose up -d open-webui
```

**Port 5000 conflict on macOS**
macOS Control Center uses port 5000. Piper is already mapped to `:5001` to avoid this.

**Container fails to start**
```bash
docker compose logs piper
docker compose logs open-webui
```

---

## Updating

```bash
# Pull latest Docker images
docker compose pull
docker compose up -d

# Update Ollama
brew upgrade ollama

# Update ComfyUI
git -C ~/ComfyUI pull
source ~/ComfyUI/venv/bin/activate
pip install -r ~/ComfyUI/requirements.txt
```
