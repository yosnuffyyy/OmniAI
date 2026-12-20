# Phase 3 cloud chat

Text chat uses an OpenAI-compatible streaming client with a closed list of destinations. No proxy, automatic fallback, arbitrary base URL or Token Plan billing. Select a provider, then type a custom model ID directly or browse examples. Find models with this key sends a GET to the selected provider only. It never sends a chat message or saves the key. Discovery can be limited by account permissions, pagination and model type. Suggestions are not entitlement checks. A failed lookup leaves manual entry available. Check availability and pricing in your provider account.

| Provider | Endpoint | Credential |
|---|---|---|
| [QwenCloud](https://docs.qwencloud.com/api-reference/preparation/api-key) | ap-southeast-1.maas.qwencloudapi.com/compatible-mode/v1/chat/completions | Singapore pay-as-you-go only. Known Token Plan prefixes are refused. |
| [OpenAI](https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create) | api.openai.com/v1/chat/completions | Regular API billing. The request sets store to false. |
| [DeepSeek](https://api-docs.deepseek.com/api/create-chat-completion) | api.deepseek.com/chat/completions | Regular API key |
| [Google Gemini](https://ai.google.dev/gemini-api/docs/openai) | generativelanguage.googleapis.com/v1beta/openai/chat/completions | Google AI Studio key. Discovery uses the native v1beta models endpoint. |
| [Anthropic](https://platform.claude.com/docs/en/cli-sdks-libraries/libraries/openai-sdk) | api.anthropic.com/v1/chat/completions | Anthropic API key. Uses the compatibility API for basic text chat. |
| [OpenRouter](https://openrouter.ai/docs) | openrouter.ai/api/v1/chat/completions | OpenRouter key. Account catalog via models/user. Downstream providers can receive content. |

## Use and consent

Start offline. To connect, turn off Offline Only in Privacy Center and save. Choose Models → Cloud in Chat. Match the host to the issuer before entering a key. Verification sends the literal prompt “Reply with OK.” after confirmation. This can cost money. No key prefix proves eligibility. A successful text stream verifies the selected model at that moment. No automatic retries. Stop cancels local receipt and cannot reverse billing.

Each confirmed chat request includes the new question and previous completed turns within this conversation. Responses render as plain text with no executable tools. Incomplete turns stay visible and are excluded from later requests. Requests ask for up to 256 output tokens for verification or 2,048 for conversation. Limits do not guarantee cost. Context is limited to 64 KiB of message text and 20 turns. Stop, disconnect or start a new chat from Chat.

HTTPS uses platform trust and refuses redirects. Providers can read and retain inputs. There is no end-to-end encryption. The ephemeral session has no URL cache, cookies or credential store. App errors exclude response bodies, headers and keys.

## Keys and history

Saving a key is optional. After successful verification, a non-synchronizing, device-only Keychain item scoped to the full provider endpoint is readable while the iPhone is unlocked. This is independent of the Library key. Use Models → Cloud → provider → Remove saved key even while offline. Revoke compromised keys with the provider. Erasing Library data does not remove provider keys.

Backgrounding, app lock and enabling Offline Only clear the active chat and in-memory key. Choose Save chat to Library, then Update saved chat to checkpoint later turns before leaving. The limit is 32 KiB per transcript. Enable encrypted Library for persistence across launches. Open the saved item in Library, reconnect to the original provider and model if necessary, then choose Resume chat. Reconnection requires its own test confirmation. Resuming does not transmit the transcript. Only completed turns go into the next confirmed prompt. Older plain transcripts remain readable. Their roles cannot be reconstructed safely.

## Verification boundary

CI uses synthetic credentials, local transport fixtures and real simulator Keychain operations. The compact push job also checks the public OpenRouter catalog without credentials. It sends no prompts. No CI job makes a billable provider request. For an authorized live check use a test account with a spending limit. Verify the destination, observe a completed reply, interrupt a second request and remove the local key. Account-specific behavior, real TLS traffic and provider billing require separate evidence.
