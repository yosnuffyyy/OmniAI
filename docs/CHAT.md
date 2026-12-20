# Phase 3 cloud chat

Text chat uses an OpenAI-compatible streaming client with a closed list of destinations. No proxy, automatic fallback, arbitrary base URL or Token Plan billing. Model suggestions are static. Check availability and pricing in your provider account.

| Provider | Endpoint | Credential |
|---|---|---|
| [QwenCloud](https://docs.qwencloud.com/api-reference/preparation/api-key) | ap-southeast-1.maas.qwencloudapi.com/compatible-mode/v1/chat/completions | Singapore pay-as-you-go only. Known Token Plan prefixes are refused. |
| [OpenAI](https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create) | api.openai.com/v1/chat/completions | Regular API billing. The request sets store to false. |
| [DeepSeek](https://api-docs.deepseek.com/api/create-chat-completion) | api.deepseek.com/chat/completions | Regular API key |

## Use and consent

Start offline. To connect, turn off Offline Only in Privacy Center and save. Choose Models → Cloud in Chat. Match the host to the issuer before entering a key. Verification sends the literal prompt “Reply with OK.” after confirmation. This can cost money. No key prefix proves eligibility. A successful text stream verifies the selected model at that moment. No automatic retries. Stop cancels local receipt and cannot reverse billing.

Each confirmed chat request includes the new question and previous completed turns within this conversation. Responses render as plain text with no executable tools. Incomplete turns stay visible and are excluded from later requests. Requests ask for up to 256 output tokens for verification or 2,048 for conversation. Limits do not guarantee cost. Context is limited to 64 KiB of message text and 20 turns. Stop, disconnect or start a new chat from Chat.

HTTPS uses platform trust and refuses redirects. Providers can read and retain inputs. There is no end-to-end encryption. The ephemeral session has no URL cache, cookies or credential store. App errors exclude response bodies, headers and keys.

## Keys and history

Saving a key is optional. After successful verification, a non-synchronizing, device-only Keychain item scoped to the full provider endpoint is readable while the iPhone is unlocked. This is independent of the Library key. Use Models → Cloud → provider → Remove saved key even while offline. Revoke compromised keys with the provider. Erasing Library data does not remove provider keys.

Backgrounding, app lock and enabling Offline Only clear the active chat and in-memory key. Save a text copy up to 32 KiB from conversation options before leaving. Library copies persist only with encrypted storage enabled. Saved copies are readable transcripts, not resumable sessions.

## Verification boundary

CI uses synthetic credentials, local transport fixtures and real simulator Keychain operations. It does not contact providers. For an authorized live check use a test account with a spending limit. Verify the destination, observe a completed reply, interrupt a second request and remove the local key. Account-specific behavior, real TLS traffic and provider billing require separate evidence.
