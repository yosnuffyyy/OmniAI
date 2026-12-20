import SwiftUI
import UniformTypeIdentifiers

private struct BundleDocument: FileDocument {
  static var readableContentTypes: [UTType] { [.data] }
  let project: CodeProject
  init(_ project: CodeProject) { self.project = project }
  init(configuration: ReadConfiguration) throws { throw ProjectIssue.denied }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: try GitBundle.export(project))
  }
}

struct ProjectGit: View {
  let project: CodeProject
  let accept: (CodeProject) throws -> Void
  @State private var message = ""
  @State private var error = ""
  @State private var exporting = false
  @State private var confirm = false
  @Environment(\.dismiss) private var dismiss
  var effects = Feedback()
  var body: some View {
    NavigationStack {
      List {
        Section {
          HStack {
            Glyph(symbol: "point.3.connected.trianglepath.dotted")
            VStack(alignment: .leading) {
              Text("main").font(.headline.monospaced())
              Text("Local Git history").font(.caption)
            }
            Spacer()
            Text("\(project.commits.count) / 20").monospacedDigit()
          }
          let paths = project.changedPaths
          if paths.isEmpty {
            Label("Working tree clean", systemImage: "checkmark.circle").foregroundStyle(
              Ink.success)
          }
          ForEach(paths, id: \.self) { path in
            HStack {
              let change =
                project.files[path] == nil
                ? "D" : project.commits.last?.files[path] == nil ? "A" : "M"
              Text(change).font(.caption.monospaced().bold()).foregroundStyle(
                change == "D" ? Ink.danger : Ink.accent)
              Text(verbatim: path).font(.subheadline.monospaced())
            }
          }
          if !paths.isEmpty {
            TextField("Commit message", text: $message).accessibilityIdentifier("commitMessage")
            Button("Commit all changes") {
              do {
                var next = project
                try next.commit(message)
                try accept(next)
              } catch { self.error = (error as? ProjectIssue)?.rawValue ?? "Couldn’t commit." }
            }.disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
              .accessibilityIdentifier("commitAll")
          }
        } footer: {
          Text(
            "Commits are local snapshots of supported text files. Save the project to keep them. Import starts a new history without reading .git or contacting a remote."
          )
        }
        if !project.commits.isEmpty {
          Section("History") {
            ForEach(project.commits.indices.reversed(), id: \.self) { i in
              let entry = project.commits[i]
              VStack(alignment: .leading) {
                Label(entry.message, systemImage: "circle.inset.filled").font(.headline)
                Text(Date(timeIntervalSince1970: Double(entry.timestamp)), style: .date).font(
                  .caption
                ).foregroundStyle(Ink.detail)
              }
            }
            Button("Export Git bundle", systemImage: "square.and.arrow.up") { confirm = true }
          }
        }
        if !error.isEmpty { Text(error).foregroundStyle(Ink.danger) }
      }.navigationTitle("Git").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Done") { dismiss() } }
        .confirmationDialog(
          "Export all commits as an unencrypted Git bundle?", isPresented: $confirm,
          titleVisibility: .visible
        ) {
          Button("Export committed files and history") { exporting = true }
        } message: {
          Text("Earlier versions may contain deleted content. Uncommitted changes are excluded.")
        }
        .fileExporter(
          isPresented: $exporting, document: BundleDocument(project), contentType: .data,
          defaultFilename: "OmniCode.bundle"
        ) { result in
          if case .failure = result { error = "Git export failed." }
        }
    }
  }
}
