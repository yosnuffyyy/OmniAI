# Provider access and billing

Planning review, 19 December 2026. No credentials validated, accounts inspected, models authorized or credits used.

**A working key answers only the authentication question.** Check the credential type, endpoint, permitted workflow, model access, capability, cost consent and current network policy independently. An unknown answer blocks the operation and explains what is missing.

| Route | Intended use | Decision for the first build |
|---|---|---|
| QwenCloud regular API | Candidate for general chat using separately billed access | Prioritize verifying a documented low-risk validation route and one text stream. Require explicit approval before any paid test. |
| QwenCloud Token Plan | Candidate for user-initiated work inside OmniCode | Keep disabled until this client's exact use qualifies. Do not route general Chat or standalone studios through the subscription by default. Never switch automatically to regular API billing. |
| On-device model | Local chat and coding, later offline voice | No provider key. Require an installed, validated model and measured resources. No remote fallback. |
| OpenAI, Anthropic, Gemini, DeepSeek, OpenRouter | Independent adapters | Verify operation by operation. Only show controls with confirmed entitlement and working integration. |
| Custom compatible endpoint | Explicitly trusted destination | Require deliberate host approval, a separate credential binding and per-operation checks. Review private-network access separately. |

[QwenCloud's overview](https://docs.qwencloud.com/token-plan/overview) describes separate credentials and endpoints for subscription and metered access. Its [usage policy](https://docs.qwencloud.com/token-plan/token-plan-permissions-and-usage) and [FAQ](https://docs.qwencloud.com/token-plan/token-plan-faq) limit the plan to interactive coding and agent tools and restrict automation. A listed media capability alone does not establish permission for a standalone studio. The user's price, allowance, tier and OmniCode eligibility remain unverified.

## Evidence required per enabled operation

Record provider, credential class, region and approved origin, endpoint and protocol, model ID, operation, accepted inputs, outputs, limits, pricing source, cancellation semantics, documented eligibility, official reference, last verification date and test result. Omit all credentials and private content. Invalidate access decisions on key, model, plan or endpoint change.

Show the destination before sending. Let the user inspect included history and attachments, especially after provider changes. Keep a local-only option available without provider signup. On exhausted quota, offer a deliberate change of route or cancellation.
