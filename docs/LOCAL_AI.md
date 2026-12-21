# On-device models

| Model | Use | Availability | Limits |
|---|---|---|---|
| Apple Intelligence | Independent chat prompts, reviewed multi-file changes, offline voice | iOS 26 SDK build, eligible device and installed system model. Voice also needs local speech support. | 2,048 input bytes and 512 response tokens for chat, 256 response tokens for voice. Code uses existing project review limits. |
| TinyStories 260K | English story continuation | Both pinned files installed and verified | 96 printable ASCII characters, up to 64 generated tokens. Greedy generation can repeat. No coding or voice support. |
| SmolLM2 135M Instruct | Short on-device conversations | [GGUF Q8_0](https://huggingface.co/bartowski/SmolLM2-135M-Instruct-GGUF/tree/09816acd5d99df7be770d85ea30822623dab342c) (144.81 MB) or [MLX 8-bit](https://huggingface.co/mlx-community/SmolLM2-135M-Instruct-8bit/tree/0f0d9b8218915bc34d401e1a340b8c049d300d5e) (146.55 MB) | 1,024 input bytes, 384 total prompt tokens including up to three recent completed exchanges, 96 generated tokens. |

Both formats use the same Swift CPU decoder with Accelerate on iOS. MLX refers to the affine 8-bit weights, without a dependency on the MLX GPU runtime. The app expands weights to floats for each request and requires more than 950 MB of available memory at startup of inference. Serious or critical thermal state prevents startup on device. These are admission limits, not performance measurements.

Local chat reuses the chat reply buffer, Stop and generation checks. A single admission token limits local generation across chat, code and voice. A chat selection changes only Chat. Apple availability is checked before generation. No automatic switch to another provider. Switching clears the active conversation. Use Save or Update to retain a snapshot. Enable the encrypted Library first for persistence across launches. Session-only records disappear when cleared. Resume requires the original local model and format. TinyStories and Apple chat restore the transcript but still answer each prompt independently.

## Installation

For [TinyStories](https://huggingface.co/karpathy/tinyllamas/tree/0bd21da7698eaf29a0d7de3992de8a46ef624add/stories260K), select stories260K.bin and tok512.bin together. For GGUF select SmolLM2-135M-Instruct-Q8_0.gguf. For MLX select model.safetensors and tokenizer.json together. Only the listed revisions are accepted. Do not import pickle checkpoints, archives or executable code. Alternatively confirm a public download with Offline Only off. Only HTTPS on Hugging Face and the specified delivery hosts is accepted. No provider credentials or prompts are sent. External file providers may use their own network access. Choose files already stored locally.

Pause preserves completed chunks in a protected partial file. Resume is manual and requires a matching byte range for a partially downloaded asset. If a server refuses the range, remove the partial file and restart. A failed digest discards the partial file. Removal leaves saved chats in the Library.

OmniAI checks sizes, pinned SHA-256 values and the expected architecture. One atomic file in Application Support holds the public assets with complete iOS file protection and backup exclusion. This is outside the encrypted Library. Remove it in Models. No bundled weights in the shipping app.

## Evidence boundaries

Apple CI uses the [publisher's reference completion](https://huggingface.co/karpathy/tinyllamas/blob/0bd21da7698eaf29a0d7de3992de8a46ef624add/stories260K/readme.md) and retrieves pinned weights into temporary test fixtures. The app tests import local files and exercise the offline path without downloading via the UI. A simulator cannot validate Apple Intelligence generation, real-device memory, thermal behavior or speech readiness. Broader model formats and device comparisons of MLX, llama.cpp and Core ML remain separate experiments.
