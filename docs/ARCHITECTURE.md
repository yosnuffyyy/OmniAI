# Architecture proposal

Build a single native iPhone app. Compose services at launch, load expensive engines only when requested and keep cloud traffic directly between the phone and the selected provider. No OmniAI account, relay, analytics SDK, remote backup or sync service.

## What happens when someone taps Send

```text
SwiftUI composer
  └─ Chat session · turn ID, user-selected context, model, retention
       └─ Native policy check · unlocked, destination, permissions, cost
            ├─ Denied → explain what needs to change, preserve the draft
            ├─ Local → resource check → installed inference engine
            └─ Cloud → approved origin → credential service → transport

Allowed stream → bounded event reader → active turn → batched UI updates
                                         ├─ Saved → encrypted history
                                         └─ Temporary → memory only
```

Select exactly one inference route. If the model cannot run or credits run out, return a recoverable error. Switching destination or billing requires a fresh decision. Recheck policy at actual dispatch and invalidate queued work on revocation. The same rules cover discovery, remote previews, media transfers, voice and runtime traffic.

**Example race.** A reply is streaming when the user taps Stop and sends a second question. Cancel the first task and freeze its partial text as interrupted. Discard late events tagged with its turn ID. A late completion cannot turn that reply into a success, append to the second reply or cause another charge. Stopping locally cannot guarantee a remote provider stops billing.

## Who owns what

| Boundary | Responsibility | Dependency rule |
|---|---|---|
| App, Features, DesignSystem | SwiftUI navigation, accessible controls, screen state and animation | Views call use cases. No network clients, keys or SQL in views. |
| Core | Typed requests, capability checks, session state, cancellation, permissions, errors and resource coordination | Portable Swift contracts. Inject clocks, storage, transports and model engines for tests. |
| Apple services | Keychain, local authentication, file protection, storage, audio routing and networking | Restrict access to narrow operations. Never return credentials to agent tools. |
| Providers | Per-provider translation and capability discovery, plus local inference behind the same text stream contract | Separate protocols for media, jobs, voice and tools. No assumptions based on chat compatibility. |
| OmniCode | Native agent controller, permission checks, workspace copies, staged diffs, rollback and runtime selection | Model location and execution runtime are independent. Runtime capabilities are explicit and revocable. |

Start with a small set of modules. Split packages when there is an independent test boundary, an optional dependency or a different release target. Keep UI work on the main actor. Give shared mutable sessions actor ownership, propagate cancellation through structured tasks and bound queues, decoding and terminal output.

## State that must survive interruptions

- **Chat** moves through draft, authorizing, streaming and one terminal state of complete, interrupted or failed. Only commit a saved response as complete after the final provider event and a successful write. Show save failures separately from generation failures. Restore incomplete turns without replaying them.
- **Media** records the user action before submission, then stores the provider job ID when known. After a disconnect reconcile by job ID or a supported idempotency mechanism. Where receipt is unknown, show uncertain status and require a deliberate decision before a potentially billable retry.
- **Voice** shows connecting, listening, thinking, speaking, muted, reconnecting, paused, ended or error based on actual events. Stop capture and playback on lock. Keep live voice distinct from Speech Studio. Require explicit transcript retention.
- **OmniCode** moves through scope, proposed plan, permission checks, staged changes, validation and user diff review. Check the original file revision at apply time. If it changed, require a new review. Preserve a checkpoint for rollback.

## Resource and build decisions

Local inference, voice and coding share a resource coordinator. Admit only combinations tested on that device class. Under pressure, pause optional work, shorten context with disclosure or unload a model. Never switch to cloud automatically. Ordinary chat starts neither an emulator nor an unused model.

Keep Development, Experimental and PAL configurations separate. Compile out unapproved modules from PAL, inspect the linked libraries and bundled assets, and test native Chat and OmniCode A with optional modules absent. See the [release review](COMPLIANCE_MATRIX.md).
