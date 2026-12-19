# UI performance

The mark has a single reveal. Studio artwork uses native shapes. There is no timer, video loop or simulated generation. Search filters at most 32 Library items, each limited to 32 KiB of UTF-8. The editor accepts longer input and explains why it cannot be added. Formatting runs locally on explicit request.

## Pending hardware checks

Profile a Release build on a smaller supported phone and an iPhone 16 Pro Max. Record OS, hardware, build, thermal state and power mode. Use the [test plan](TEST_PLAN.md) for launch repetitions and future streaming workloads. With synthetic data, measure the following in Instruments.

- Launch through the first interactive frame, then repeat with a saved privacy setting.
- Scroll through all studios, switch tabs while editing and type with the keyboard visible.
- Fill the Library with maximum-sized drafts, search, favorite and clear them.
- Validate JSON near the byte limit. Review layout costs and memory when output contains a very long line.
- Repeat with motion reduced. Check animation hitches and memory after backgrounding and returning.

Simulator captures establish layout evidence only. Frame rate, touch latency, peak memory, thermal load, energy impact and sustained performance have not been measured.
