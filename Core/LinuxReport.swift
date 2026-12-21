#if OMNI_C_REPORT || SWIFT_PACKAGE
  import Foundation

  /// Only the five counters from the successful isolated runner cross this boundary.
  struct LinuxReport: Sendable {
    let boot: Int
    let recovery: Int
    let peakKiB: Int
    let checkpointBytes: Int
    let consoleBytes: Int

    init?(_ data: Data) {
      guard data.count <= 128, let values = try? JSONDecoder().decode([Int].self, from: data),
        values.count == 5, (1...60000).contains(values[0]), (1...60000).contains(values[1]),
        (1...262144).contains(values[2]), (4126...1_049_116).contains(values[3]),
        (values[3] - 28).isMultiple(of: 4098), (1...65536).contains(values[4])
      else { return nil }
      boot = values[0]
      recovery = values[1]
      peakKiB = values[2]
      checkpointBytes = values[3]
      consoleBytes = values[4]
    }
  }
#endif
