#if OMNI_C
  import Foundation
  import OmniLinux

  /// No host pathname, callback to Swift, or user-provided executable reaches TinyEMU.
  actor LinuxMachine {
    private final class Handle {
      let raw: OpaquePointer
      init(_ disk: Data) throws {
        guard
          let vm = disk.withUnsafeBytes({ bytes in
            oc_start(bytes.bindMemory(to: UInt8.self).baseAddress, Int32(bytes.count))
          })
        else { throw LinuxFailure.stopped }
        raw = vm
      }
      deinit { oc_destroy(raw) }
    }

    private var guest: Handle?
    private static func image() -> Data { Data(bytes: oc_root(), count: LinuxDisk.size) }

    func boot(_ disk: LinuxDisk?) throws -> String {
      try Task.checkCancellation()
      guard guest == nil else { throw LinuxFailure.stopped }
      let base = Self.image()
      guest = try Handle(disk?.restore(base: base) ?? base)
      _ = try exchange("", until: "# ")
      _ = try shell("/bin/busybox mount -t proc proc /proc")
      let result = try shell("/bin/busybox uname -sm")
      guard result.contains("Linux riscv64") else { throw LinuxFailure.stopped }
      return "Linux riscv64"
    }

    func send(_ command: LinuxCommand) throws -> String {
      try shell(command.line)
    }

    private func shell(_ line: String) throws -> String {
      let token = "oc" + UUID().uuidString
      let result = try exchange(line + "; echo oc'" + token.dropFirst(2) + "'\n", until: token)
      // The console echoes the request before its response.
      var lines = result.components(separatedBy: "\n")
      if let echo = lines.lastIndex(where: { $0.contains("; echo oc'") }) {
        lines.removeFirst(echo + 1)
      }
      let text = lines.joined(separator: "\n").replacingOccurrences(of: token, with: "")
      return String(
        text.unicodeScalars.filter {
          $0.value == 10 || $0.value == 9 || (32...126).contains($0.value)
        }
      ).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func shutdown() throws -> LinuxDisk {
      guard let vm = guest else { throw LinuxFailure.stopped }
      defer { guest = nil }
      _ = try exchange("/bin/busybox sync; /bin/busybox poweroff -f\n", until: nil)
      var disk = Data(count: LinuxDisk.size)
      let ok = disk.withUnsafeMutableBytes { bytes in
        oc_snapshot(vm.raw, bytes.bindMemory(to: UInt8.self).baseAddress, Int32(bytes.count))
      }
      guard ok == 1 else { throw LinuxFailure.disk }
      return try LinuxDisk(base: Self.image(), disk: disk)
    }

    private func exchange(_ request: String, until marker: String?) throws -> String {
      guard let guest, request.utf8.count <= 512 else { throw LinuxFailure.stopped }
      let bytes = Array(request.utf8)
      var sent = 0
      var output = Data()
      var chunk = [UInt8](repeating: 0, count: 65536)
      let end = ContinuousClock.now.advanced(by: .seconds(12))
      for _ in 0..<6000 {
        try Task.checkCancellation()
        guard ContinuousClock.now < end else { throw LinuxFailure.limit }
        var written: Int32 = 0
        let value = bytes.withUnsafeBufferPointer { buffer in
          oc_step(
            guest.raw, buffer.baseAddress?.advanced(by: sent), Int32(bytes.count - sent), &chunk,
            65536, &written)
        }
        guard value >= 0, written >= 0, Int(written) + output.count <= 65536 else {
          throw LinuxFailure.limit
        }
        if value == 0 {
          guard marker == nil else { throw LinuxFailure.stopped }
          return ""
        }
        sent += Int(value) - 1
        if written > 0 {
          output.append(contentsOf: chunk.prefix(Int(written)))
          if let marker, sent == bytes.count, output.range(of: Data(marker.utf8)) != nil {
            return String(decoding: output, as: UTF8.self).replacingOccurrences(of: "\r", with: "")
          }
        }
      }
      throw LinuxFailure.limit
    }
  }
#endif
