# Accessibility review

The [palette test](../Tests/PaletteTests.swift) reads the sRGB values in the asset catalog for light, dark and both increased contrast appearances. It checks 100 opaque foreground and surface combinations using relative luminance. Minimum measured ratios after rounding are 4.74 to 1 for ordinary text and 3.44 to 1 for outlines. These checks exclude system chrome, disabled states, blends and illustrations.

The welcome strip stacks at XX Large and above. In portrait the welcome actions stay above the home indicator while the content scrolls. Landscape places those actions inside the scroll view. The appearance picker switches to a menu for accessibility sizes. Selection has a checkmark and outline. Errors have text. The mark and studio illustrations are hidden from assistive technologies. System Reduce Motion takes precedence over the app preference. Reduce Transparency disables the glow.

[Simulator inventory](UI_REVIEW.md) covers the scripted route. Phone checks remain open for VoiceOver order and announcements, Switch Control, larger text throughout the editors, keyboard navigation, rotation, right-to-left layouts, touch targets, contrast of system controls and interruption during transitions. No accessibility certification is implied.
