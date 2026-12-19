# OmniAI on iPhone

Use the three-ring Orbit mark for launch, onboarding and the Chat empty state. It identifies OmniAI. It never indicates microphone or network activity. SF Symbols identify actions and destinations. Keep the native tab bar visible while navigating within each workspace.

## Visual decisions

| Element | Rule |
|---|---|
| Canvas | Off-white #F8F7FB in light mode, graphite #0C0B10 in dark mode. Use Surface for grouped rows and Selection with a visible outline for focus. |
| Action | Violet #6941C6 with white type in light mode. Lavender #A78BFA with #151024 type in dark mode. Reserve the filled button for the next step. |
| Confirmation | Pair green checks with explicit text. Only show the Keychain confirmation after a verified save. |
| Type | Rounded large titles for onboarding, system text for reading and monospaced JSON. Body and labels follow Dynamic Type. |
| Geometry | Use 20-point side insets, a 480-point reading limit in onboarding, 18-point surface corners, 24-point composer corners and a minimum 54-point primary action. |
| Navigation | Give each tab its own navigation stack. Keep draft text in the parent workspace. Present provider browsing in a sheet with a visible Done action. |
| Appearance | System, Light and Dark use the same tokens. Replace the segmented appearance control with a menu at accessibility text sizes. |
| Privacy | Cover the scene while inactive. Do not confuse this cover with authentication, screenshot prevention or secure deletion. |

The [asset catalog](../App/Assets.xcassets) includes light, dark and increased contrast colors. The three icon appearances use the same tilted ellipses as the SwiftUI mark. Keep accent colors out of errors and confirmations. Use [the gallery](../App/ComponentGallery.swift) to inspect controls, validation, artwork and accessible text before changing a token.

## Review

Open the screenshot artifacts on both devices. Check that buttons clear the home indicator, that the smallest display can scroll to all controls and that text remains readable on actual surfaces. Check keyboard dismissal, Switch Control, VoiceOver focus and announcements, Increased Contrast, Reduce Transparency and Reduce Motion manually on a phone. Screenshot inspection alone cannot establish accessibility compliance.

Implementation lives in [DesignSystem.swift](../App/DesignSystem.swift). The [motion guide](ANIMATION_GUIDELINES.md) describes the transition rules.
