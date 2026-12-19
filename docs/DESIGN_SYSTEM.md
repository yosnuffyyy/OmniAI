# OmniAI on iPhone

Use the six-loop Orbit mark for launch, onboarding and the Chat empty state. It identifies OmniAI. It never indicates microphone or network activity. SF Symbols identify actions and destinations. Keep the native tab bar visible while navigating within each workspace.

## Visual decisions

| Element | Rule |
|---|---|
| Canvas | Near-white in light mode, graphite in dark mode. Use semantic system surfaces for lists and editors. |
| Action | Deep blue with white type in light mode. Periwinkle with black type in dark mode. Reserve the filled button for the next step. |
| Confirmation | Pair green checks with explicit text. Only show the Keychain confirmation after a verified save. |
| Type | Rounded large titles for onboarding, system text for reading and monospaced JSON. Body and labels follow Dynamic Type. |
| Geometry | Use 24-point side insets, a 480-point reading limit in onboarding, 20-point surface corners and a minimum 54-point primary action. |
| Navigation | Give each tab its own navigation stack. Keep draft text in the parent workspace. Present provider browsing in a sheet with a visible Done action. |
| Appearance | System, Light and Dark use the same tokens. Replace the segmented appearance control with a menu at accessibility text sizes. |
| Privacy | Cover the scene while inactive. Do not confuse this cover with authentication, screenshot prevention or secure deletion. |

## Review

Open the screenshot artifacts on both devices. Check that buttons clear the home indicator, that the smallest display can scroll to all controls and that text remains readable on actual surfaces. Check keyboard dismissal, Switch Control, VoiceOver focus and announcements, Increased Contrast, Reduce Transparency and Reduce Motion manually on a phone. Screenshot inspection alone cannot establish accessibility compliance.

Implementation lives in [DesignSystem.swift](../App/DesignSystem.swift). The [motion guide](ANIMATION_GUIDELINES.md) describes the transition rules.
