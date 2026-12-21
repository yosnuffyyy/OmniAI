# UI performance

The mark has a single reveal. Studio artwork uses native shapes. There is no timer, video loop or simulated generation. Search filters at most 32 Library items, each limited to 32 KiB of UTF-8. The editor accepts longer input and explains why it cannot be added. Formatting runs locally on explicit request.

## Phase 9 simulator measurements

Both simulator profiles run the app and UI tests in Release with optimization and testability enabled. The separate generic Release build retains production settings. Each performance-compact or performance-max Actions artifact contains five raw samples in nanoseconds, medians, the revision and simulator runtime. Compare the same workload and profile across repeated runs. Investigate consistent regressions with Instruments before setting budgets.

Each sample replays 100 synthetic question/answer pairs in five 20-turn chats through LiveChat. Each answer has 16 Unicode chunks delivered as fast as possible. The five samples total 1,000 messages across 25 chats. The test also times Stop through task completion after a partial reply, a case-insensitive search across 32 full 32 KiB drafts, and formatting a 32 KiB JSON string. Test transport, policy and credentials are synthetic. No provider requests or private content enter the measurements.

The observation regression test watches the transcript collection and the active reply separately. Only the reply should signal a change while streaming. This checks notification scope, not frame time. Replay excludes rendering and network delays. Stop excludes touch handling and real provider cancellation. The simulator host does not emulate the phone's processing speed.

## Pending hardware checks

Profile a Release build on a smaller supported phone and an iPhone 16 Pro Max. Record OS, hardware, build, thermal state and power mode. Use the [test plan](TEST_PLAN.md) for launch repetitions and future streaming workloads. With synthetic data, measure the following in Instruments.

- Launch through the first interactive frame, then repeat with a saved privacy setting.
- Scroll through all studios, switch tabs while editing and type with the keyboard visible.
- Fill the Library with maximum-sized drafts, search, favorite and clear them.
- Validate JSON near the byte limit. Review layout costs and memory when output contains a very long line.
- Repeat with motion reduced. Check animation hitches and memory after backgrounding and returning.

Simulator captures establish layout evidence only. Frame rate, touch latency, peak memory, thermal load, energy impact and sustained performance have not been measured.
