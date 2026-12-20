import SwiftUI

struct MediaEditor: View {
  let job: MediaJob
  let data: Data
  @Environment(Session.self) private var session
  @Environment(\.dismiss) private var dismiss
  @State private var plan = EditPlan()
  @State private var result: Data?
  @State private var original = false
  @State private var task: Task<Void, Never>?
  @State private var saved = false
  @State private var message = ""
  @State private var title = ""
  @State private var peaks: [Double] = []

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          if result != nil {
            Picker("Compare", selection: $original) {
              Text("Original").tag(true)
              Text("Edited").tag(false)
            }.pickerStyle(.segmented)
          }
          let showEdit = !original && result != nil
          MediaPreview(
            job: showEdit ? job.editedCopy : job, allowEditing: false,
            data: showEdit ? result ?? data : data
          ).id(showEdit)
          controls.disabled(task != nil)
          if task != nil {
            ProgressView("Rendering on device…")
          } else {
            Button("Preview edit") { render() }.buttonStyle(PrimaryAction()).disabled(
              plan == EditPlan())
            Button("Reset adjustments") { plan = EditPlan() }
          }
          if let result, session.vault.enabled, !saved {
            TextField("Name this copy", text: $title).textFieldStyle(.roundedBorder)
            Button("Save encrypted copy") { save(result) }.buttonStyle(PrimaryAction()).disabled(
              task != nil)
          }
          if !message.isEmpty { Text(message).accessibilityIdentifier("editStatus") }
          Text(
            "Edits run on this iPhone. The original stays unchanged. Audio edits export as WAV. Video edits export as MP4 up to 720p."
          ).font(.footnote).foregroundStyle(Ink.detail)
        }.padding()
      }.navigationTitle("Edit " + job.studio.rawValue).navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Done") { dismiss() } }
    }
    .task {
      if job.studio != .video && job.studio != .image {
        peaks = (try? await MediaRenderer.waveform(data, job.fileType)) ?? []
      }
    }
    .onChange(of: plan) { _, _ in
      result = nil
      original = false
      saved = false
      message = ""
    }
    .onChange(of: session.active) { _, active in
      if !active {
        task?.cancel()
        dismiss()
      }
    }
    .onDisappear { task?.cancel() }
  }

  @ViewBuilder private var controls: some View {
    if job.studio == .image {
      Picker("Rotate", selection: $plan.rotation) {
        ForEach(0..<4, id: \.self) { Text("\($0*90)°").tag($0) }
      }.pickerStyle(.segmented)
      adjust("Center crop", $plan.crop, 0.25...1)
      adjust("Brightness", $plan.brightness, -0.5...0.5)
      adjust("Contrast", $plan.contrast, 0.5...2)
      adjust("Saturation", $plan.saturation, 0...2)
    } else {
      if !peaks.isEmpty {
        HStack(spacing: 1) {
          ForEach(peaks.indices, id: \.self) { index in
            let position = Double(index) / Double(peaks.count)
            Capsule().fill(
              position >= plan.start && position < plan.end ? Ink.accent : Ink.detail.opacity(0.3)
            )
            .frame(height: max(2, 64 * peaks[index]))
          }
        }.frame(height: 68).accessibilityLabel("Original audio waveform")
      }
      adjust("Start", $plan.start, 0...max(0.01, plan.end - 0.01))
      adjust("End", $plan.end, min(0.99, plan.start + 0.01)...1)
      if job.studio == .video {
        adjust("Speed", $plan.speed, 0.5...2)
        Toggle("Remove audio", isOn: $plan.muted)
      } else {
        adjust("Volume", $plan.gain, 0...2)
        adjust("Fade in and out", $plan.fade, 0...0.5)
      }
    }
  }
  private func adjust(_ label: String, _ value: Binding<Double>, _ range: ClosedRange<Double>)
    -> some View
  {
    VStack(alignment: .leading) {
      LabeledContent(
        label, value: value.wrappedValue.formatted(.percent.precision(.fractionLength(0))))
      Slider(value: value, in: range, step: 0.01) { Text(label) }
        .accessibilityValue(value.wrappedValue.formatted(.percent.precision(.fractionLength(0))))
    }
  }
  private func render() {
    guard task == nil else { return }
    result = nil
    message = ""
    original = false
    saved = false
    task = Task {
      defer { task = nil }
      do {
        let bytes = try await MediaRenderer.render(plan, job: job, data: data)
        try Task.checkCancellation()
        if session.active {
          result = bytes
          message = "Edited preview ready."
        }
      } catch { message = "Couldn’t render. Try a shorter selection or a smaller file." }
    }
  }
  private func save(_ bytes: Data) {
    guard task == nil else { return }
    let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
    task = Task {
      defer { task = nil }
      do {
        _ = try await session.vault.record(
          job.editedCopy, prompt: name.isEmpty ? "Edited " + job.studio.rawValue : name, data: bytes
        )
        saved = true
        message = "Saved a new encrypted copy."
      } catch { message = "Couldn’t save. Check free space and Library capacity." }
    }
  }
}
