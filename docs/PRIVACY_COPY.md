# Privacy wording

Welcome links to Privacy & open source. Keep these statements limited to the shipping build. Recheck them whenever a dependency or data flow changes.

| Visible text | Scope and conditions |
|---|---|
| Open source | The public [repository](https://github.com/yosnuffyyy/OmniAI) includes the [MIT license](../LICENSE). Show the selectable address in Offline Only. Enable external links after the user saves an online preference. |
| No account | The app starts without an OmniAI account. A future provider may have separate requirements. |
| No analytics | No usage reporting or advertising SDK in the preview. This says nothing about OS diagnostics or third-party retention. |
| Privacy setting encrypted | Display after saving the Offline Only flag and reading it back from Keychain. Appearance, reduced motion and haptics use ordinary preferences. |
| Session drafts | Temporary by default. After explicit consent, Library entries and favorites persist in a local encrypted file. Editor text stays temporary. Removal makes no promise of secure erasure. |

The preview has optional [app lock](STORAGE.md) and [optional cloud chat](CHAT.md). Providers receive confirmed messages and completed turns over HTTPS. No synced history or end-to-end messaging. Avoid claims about encryption of all content. Include the receiving provider, applicable retention and potential charges before introducing a real transfer.
