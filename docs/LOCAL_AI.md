# On-device models

| Model | Use | Availability | Limits |
|---|---|---|---|
| Apple Intelligence | Independent chat prompts, reviewed multi-file changes, offline voice | iOS 26 SDK build, eligible device and installed system model. Voice also needs local speech support. | 2,048 input bytes and 512 response tokens for chat, 256 response tokens for voice. Code uses existing project review limits. |
| TinyStories 260K | English story continuation | Both pinned files installed and verified | 96 printable ASCII characters, up to 64 generated tokens. Greedy generation can repeat. No coding or voice support. |

Local chat reuses the chat reply buffer, Stop and generation checks. A single admission token limits local generation across chat, code and voice. A chat selection changes only Chat. Apple availability is checked before generation. No automatic switch to another provider. Switching clears the active conversation. Local chat does not write prompts or replies to the Library.

## Installation

The exact [published model and tokenizer](https://huggingface.co/karpathy/tinyllamas/tree/0bd21da7698eaf29a0d7de3992de8a46ef624add/stories260K) are the only supported imports. Store both in On My iPhone and select together. Do not import pickle checkpoints, archives or executable code. Alternatively confirm a public download with Offline Only off. Only HTTPS on Hugging Face and the specified delivery hosts is accepted. No provider credentials or prompts are sent. External file providers may use their own network access. Choose files already stored locally.

OmniAI checks sizes, pinned SHA-256 values and the expected architecture. One atomic file in Application Support holds the public assets with complete iOS file protection and backup exclusion. This is outside the encrypted Library. Remove it in Models. No bundled weights in the shipping app.

## Evidence boundaries

Apple CI uses the [publisher's reference completion](https://huggingface.co/karpathy/tinyllamas/blob/0bd21da7698eaf29a0d7de3992de8a46ef624add/stories260K/readme.md) and retrieves pinned weights into temporary test fixtures. The app tests import local files and exercise the offline path without downloading via the UI. A simulator cannot validate Apple Intelligence generation, real-device memory, thermal behavior or speech readiness. Broader model formats and device comparisons of MLX, llama.cpp and Core ML remain separate experiments.
