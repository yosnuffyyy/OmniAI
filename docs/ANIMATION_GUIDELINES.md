# Motion and feedback

| Interaction | Treatment | Reduced motion |
|---|---|---|
| Orbit mark | Six capsules fan out once over 550 ms with a low-bounce spring | Show the final shape immediately |
| Onboarding | Move the incoming step from the direction of travel over 300 ms. Fade the outgoing step. | Replace the step immediately |
| Route selection | Update the outline and selected icon over 150 ms | Immediate |
| Primary button | Compress to 97.7% on press over 160 ms and dim slightly | Only dim |
| Enter workspace | Dissolve over 240 ms | Replace immediately |

Use native feedback for tab selection and successful verification. Keep system sheet and navigation gestures. Do not simulate progress or loop the mark while waiting. Real work owns the loading state. Test fast Back and Continue sequences and app interruption on a device. These timings are design inputs, not performance measurements.
