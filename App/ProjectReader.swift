import Darwin
import Foundation

enum ProjectReader {
  static func load(_ url: URL) async throws -> CodeProject {
    try Task.checkCancellation()
    guard url.isFileURL, url.startAccessingSecurityScopedResource() else {
      throw ProjectIssue.denied
    }
    defer { url.stopAccessingSecurityScopedResource() }
    var error: NSError?
    var result: Result<CodeProject, Error>?
    NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &error) {
      location in
      result = Result { try read(location) }
    }
    guard error == nil, let result else { throw ProjectIssue.denied }
    return try result.get()
  }

  static func read(_ url: URL) throws -> CodeProject {
    let root = open(url.path, O_DIRECTORY | O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
    guard root >= 0 else { throw ProjectIssue.denied }
    defer { close(root) }
    var files: [String: String] = [:]
    var remaining = 262144
    var visits = 0
    func walk(_ parent: Int32, _ prefix: String, _ depth: Int) throws {
      guard depth <= 5 else { throw ProjectIssue.limit }
      let copy = dup(parent)
      guard copy >= 0 else { throw ProjectIssue.denied }
      guard let directory = fdopendir(copy) else {
        close(copy)
        throw ProjectIssue.denied
      }
      defer { closedir(directory) }
      while true {
        try Task.checkCancellation()
        errno = 0
        guard let item = readdir(directory) else {
          if errno != 0 { throw ProjectIssue.denied }
          break
        }
        var entry = item.pointee
        let length = Int(entry.d_namlen)
        let name = withUnsafeBytes(of: &entry.d_name) {
          String(decoding: $0.prefix(length), as: UTF8.self)
        }
        if name == "." || name == ".." { continue }
        visits += 1
        guard visits <= 512 else { throw ProjectIssue.limit }
        if name.hasPrefix(".") || ["node_modules", "build", "DerivedData", "Pods"].contains(name) {
          continue
        }
        guard CodeProject.safeComponent(name) else { throw ProjectIssue.scope }
        var info = stat()
        guard fstatat(parent, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
          throw ProjectIssue.denied
        }
        let kind = info.st_mode & S_IFMT
        let folder = kind == S_IFDIR
        guard folder || kind == S_IFREG else { throw ProjectIssue.scope }
        if !folder && !CodeProject.types.contains((name as NSString).pathExtension.lowercased()) {
          continue
        }
        let child = openat(
          parent, name, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK | (folder ? O_DIRECTORY : 0))
        guard child >= 0 else { throw ProjectIssue.denied }
        defer { close(child) }
        var opened = stat()
        guard fstat(child, &opened) == 0, opened.st_dev == info.st_dev,
          opened.st_ino == info.st_ino, opened.st_mode & S_IFMT == kind
        else { throw ProjectIssue.conflict }
        if folder {
          try walk(child, prefix + name + "/", depth + 1)
        } else {
          guard opened.st_nlink == 1 else { throw ProjectIssue.scope }
          guard files.count < 32, opened.st_size <= min(remaining, DraftShelf.byteLimit) else {
            throw ProjectIssue.limit
          }
          let handle = FileHandle(fileDescriptor: child, closeOnDealloc: false)
          let data = try handle.read(upToCount: DraftShelf.byteLimit + 1) ?? Data()
          guard data.count == opened.st_size, let text = String(data: data, encoding: .utf8) else {
            throw ProjectIssue.scope
          }
          remaining -= data.count
          files[prefix + name] = text
        }
      }
    }
    try walk(root, "", 0)
    return try CodeProject(files: files)
  }
}
