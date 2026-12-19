# How we build OmniAI

These are exit criteria, not progress claims. The phase numbers refer to the master directive. Move to the next feature when its dependencies have evidence. Keep independent investigations moving.

| Phase | Work | Proof before calling it done |
|---|---|---|
| 0 · Foundation | Inventory tools, verify origins and licenses, pin the minimum toolchain, record installation checks, establish local version control and an Apple build path. Review the [threat model](docs/THREAT_MODEL.md). | Reproduce a clean portable test run and an iOS build from recorded versions. No private uploads or credentials required. |
| 1 · Native experience | Launch, adaptive navigation, onboarding, model selection, Settings and Privacy Center. Develop the design system in these flows. | Navigate on a small iPhone and the primary device. Check accessibility, keyboard, themes, interrupted transitions and restoration. |
| 2 · Storage | Device-only credentials, encrypted conversations and drafts, lock, temporary mode, backup exclusions, migration and deletion. | Recover a saved thread after interruption. Inspect local artifacts. Corruption must never trigger plaintext storage or automatic data reset. |
| 3 · Chat | One eligible cloud adapter first, followed by additional adapters and custom endpoints. Share the streaming contract with local inference. | Run the [first demonstration](README.md) with an authorized provider. Pass the [chat checks](docs/TEST_PLAN.md) including refusal cases. |
| 4 · Create and voice | Start with Image, then add recoverable Video jobs. Gate Speech, Sound Effects and Music independently. Integrate live voice directly into Chat. | Verify real generation per supported operation, protected Library playback and export, safe recovery without duplicate charges, and both voice paths on a phone. |
| 5 · OmniCode A | Native project import, browsing, search, explicit tools, task plan, staged edits, validation, diff and rollback. | Fix a fixture project. Reject an edit, resolve a concurrent change and undo an approved edit. Run with B and C absent. |
| 6 · OmniCode B | Compare interpreted WASI utilities with Linux userspace emulation on the same tasks. | Publish measured command compatibility, resource use, isolation and license findings. Record a decision or keep both experimental. |
| 7 · OmniCode C | Test an interpreted Linux guest with a minimal kernel, root filesystem, bounded console and protected disk overlay. | Demonstrate boot, command, checkpoint, recovery and shutdown within measured limits. Review distribution separately. |
| 8 · Local AI integration | Turn early experiments into a tested catalog, explicit import and downloads, model switching and workload limits across chat, coding and voice. | Verify offline use after installation. Reject unsupported combinations on each tested device. |
| 9 · Optimization | Repeat all baseline workloads on release builds and smaller supported devices. | Explain regressions with traces, fix unacceptable ones, and retest. |
| 10 · Release | Independent security, accessibility, privacy, licensing, regional and distribution reviews. | Inspect exact binaries, test install and update, and obtain explicit authorization before any submission or publication. |

## First engineering task

Build a small, portable Swift package that answers **may this action run?** Start with tests for locked state, Offline Only, unknown eligibility, credential origin mismatch, missing paid-use consent and one permitted path each for local and cloud chat. Feed decisions into a recording transport in tests. A denial must result in zero dispatches and zero credential reads. Repeat after revoking permission between decision and dispatch.

The portable package now exercises admission and cancellation. Connect the gate to actual provider transports and add credential access counters. Keep fixtures out of production. Add device and network evidence before claiming enforcement. [Environment details](docs/TOOLCHAIN.md)

## Early experiments alongside phases 1–3

1. **Local inference.** Compare MLX Swift LM, llama.cpp and Core ML candidates on the smallest suitable licensed models. Record the exact revision, prompt, context, cold load, first token, throughput, memory and heat. Defer larger downloads until explicitly selected.
2. **Live voice.** Test offline recognition → local model → offline synthesis in airplane mode. Separately test one provider's documented realtime connection, including interruption, mute, route changes and lock. Defer any adapter that needs a private token broker incompatible with the product.
3. **Distribution.** Review executable content and licensing before investing in runtime integrations. A failed guest experiment must leave native chat and A independently buildable.

Repeat performance and accessibility checks from the first screen onward. Phases 8 and 9 consolidate earlier measurements.
