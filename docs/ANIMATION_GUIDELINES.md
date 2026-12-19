# Motion and feedback

| Interaction | Treatment | Reduced motion |
|---|---|---|
| Orbit mark | Three rings spread and rotate once on Welcome over 540 ms | Show the final shape immediately |
| Welcome text | Heading and trust strip rise 8 points and fade in over 300 ms. Actions work immediately. | Show immediately |
| Onboarding | Move the incoming step from the direction of travel over 300 ms. Fade the outgoing step. | Replace the step immediately |
| Route selection | Update the outline and selected icon over 180 ms | Immediate |
| Primary button | Compress to 98% on press over 160 ms and dim slightly | Only dim |
| Enter workspace | Dissolve over 240 ms | Replace immediately |

Respect system Reduce Motion and the app’s additional motion switch. Reduce Transparency removes the glow. The haptics preference applies to tab and route selection, saving a draft and verifying a preference. Keep system sheet and navigation gestures. Do not simulate progress or loop the mark while waiting. Real work owns the loading state. Test fast Back and Continue sequences and app interruption on a device. These timings are design inputs, not performance measurements.
