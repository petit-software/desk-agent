import AgentMatrixProtocol
import SwiftUI
import UniformTypeIdentifiers

public struct AnimationDesignerView: View {
    @State private var design = AnimationDesignDocument()
    @State private var selectedFrameIndex = 0
    @State private var tool = AnimationPaintTool.paint
    @State private var paintColor = AnimationDesignPaletteColor.blue
    @State private var isPreviewPlaying = false
    @State private var previewStartedAt = Date()
    @State private var previewElapsedMilliseconds = 0
    @State private var exportDocument: AnimationDesignFileDocument?
    @State private var isExporting = false
    @State private var exportErrorMessage: String?

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            editor
            Divider()
            timeline
            Divider()
            exportBar
        }
        .frame(minWidth: 780, minHeight: 640)
        .fileExporter(
            isPresented: $isExporting,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "DeskAgent-\(design.state.rawValue)-animation"
        ) { result in
            if case let .failure(error) = result {
                exportErrorMessage = error.localizedDescription
            }
        }
        .alert(
            "Couldn’t Export Animation",
            isPresented: Binding(
                get: { exportErrorMessage != nil },
                set: { if !$0 { exportErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exportErrorMessage ?? "The animation could not be exported.")
        }
    }

    private var header: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Animation Designer")
                    .font(.title2.weight(.semibold))
                Text("Build one state animation, frame by frame.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Assigned state", selection: $design.state) {
                ForEach(DisplayState.allCases) { state in
                    Text(state.title).tag(state)
                }
            }
            .frame(width: 210)
            Toggle("Loop", isOn: $design.loop)
                .toggleStyle(.switch)
                .fixedSize()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }

    private var editor: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Frame \(selectedFrameIndex + 1)")
                        .font(.headline)
                    Spacer()
                    Text("\(activePixelCount) active")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                EditableMatrixGridView(
                    frame: selectedFrameBinding,
                    tool: tool,
                    paintColor: paintPixel
                )
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            VStack(alignment: .leading, spacing: 16) {
                Text("Paint")
                    .font(.headline)
                Picker("Tool", selection: $tool) {
                    ForEach(AnimationPaintTool.allCases) { tool in
                        Label(tool.title, systemImage: tool.symbolName)
                            .tag(tool)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Matrix Colors")
                        Spacer()
                        Text(paintColor.title)
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption)

                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4),
                        spacing: 8
                    ) {
                        ForEach(AnimationDesignPaletteColor.allCases) { color in
                            Button {
                                paintColor = color
                                tool = .paint
                            } label: {
                                Circle()
                                    .fill(swiftUIColor(color.pixel))
                                    .frame(width: 28, height: 28)
                                    .overlay {
                                        Circle()
                                            .stroke(Color.primary.opacity(0.2), lineWidth: 1)
                                    }
                                    .padding(4)
                                    .overlay {
                                        Circle()
                                            .stroke(
                                                color == paintColor ? Color.accentColor : Color.clear,
                                                lineWidth: 2
                                            )
                                    }
                            }
                            .buttonStyle(.plain)
                            .help(color.title)
                            .accessibilityLabel(color.title)
                            .accessibilityAddTraits(color == paintColor ? .isSelected : [])
                        }
                    }
                }

                Divider()

                Text("Frame")
                    .font(.headline)
                Stepper(value: durationBinding, in: 33...10_000, step: 10) {
                    HStack {
                        Text("Duration")
                        Spacer()
                        Text("\(design.frames[selectedFrameIndex].durationMs) ms")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                Button {
                    clearSelectedFrame()
                } label: {
                    Label("Clear Frame", systemImage: "circle.dashed")
                }

                Divider()

                Text("Preview")
                    .font(.headline)
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPreviewPlaying)) { context in
                    MatrixGridView(
                        frame: previewFrame(at: context.date),
                        brightness: GeneratedAnimations.brightnessLimit,
                        showsBloom: false
                    )
                }
                .frame(width: 160, height: 160)
                .frame(maxWidth: .infinity)

                HStack {
                    Button {
                        togglePreviewPlayback()
                    } label: {
                        Label(
                            isPreviewPlaying ? "Pause" : "Play",
                            systemImage: isPreviewPlaying ? "pause.fill" : "play.fill"
                        )
                    }
                    Button {
                        resetPreview()
                    } label: {
                        Image(systemName: "backward.end.fill")
                    }
                    .help("Restart preview")
                    .accessibilityLabel("Restart preview")
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(width: 250)
            .frame(maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Frames")
                    .font(.headline)
                Text("\(design.frames.count)")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    addFrame()
                } label: {
                    Label("Add", systemImage: "plus")
                }
                Button {
                    duplicateSelectedFrame()
                } label: {
                    Label("Duplicate", systemImage: "plus.square.on.square")
                }
                Button {
                    deleteSelectedFrame()
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .disabled(design.frames.count == 1)
            }

            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(design.frames.indices, id: \.self) { index in
                        Button {
                            pausePreview()
                            selectedFrameIndex = index
                        } label: {
                            VStack(spacing: 4) {
                                MatrixGridView(
                                    frame: renderedFrame(design.frames[index]),
                                    brightness: GeneratedAnimations.brightnessLimit,
                                    showsBloom: false
                                )
                                .frame(width: 72, height: 72)
                                Text("\(index + 1)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(index == selectedFrameIndex ? Color.accentColor.opacity(0.12) : .clear)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(
                                        index == selectedFrameIndex ? Color.accentColor : Color.clear,
                                        lineWidth: 2
                                    )
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Frame \(index + 1)")
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.visible)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    private var exportBar: some View {
        HStack(spacing: 10) {
            if design.containsSustainedFullWhiteFrame {
                Label(
                    "A sustained frame lights all 25 pixels white.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.callout)
                .foregroundStyle(.orange)
            } else {
                Text("Exports a design file only. Built-in animations stay unchanged.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                exportAnimation()
            } label: {
                Label("Export JSON…", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("s", modifiers: .command)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    private var selectedFrameBinding: Binding<AnimationDesignFrame> {
        Binding(
            get: { design.frames[selectedFrameIndex] },
            set: { design.frames[selectedFrameIndex] = $0 }
        )
    }

    private var durationBinding: Binding<Int> {
        Binding(
            get: { design.frames[selectedFrameIndex].durationMs },
            set: { design.frames[selectedFrameIndex].durationMs = min(max($0, 33), 10_000) }
        )
    }

    private var paintPixel: RGBPixel {
        paintColor.pixel
    }

    private func swiftUIColor(_ pixel: RGBPixel) -> Color {
        Color(
            red: Double(pixel.red) / 255,
            green: Double(pixel.green) / 255,
            blue: Double(pixel.blue) / 255
        )
    }

    private var activePixelCount: Int {
        design.frames[selectedFrameIndex].rows
            .flatMap { $0 }
            .compactMap { $0 }
            .filter { RGBPixel(hexString: $0) != .off }
            .count
    }

    private func addFrame() {
        pausePreview()
        let duration = design.frames[selectedFrameIndex].durationMs
        design.frames.append(.blank(durationMs: duration))
        selectedFrameIndex = design.frames.count - 1
    }

    private func duplicateSelectedFrame() {
        pausePreview()
        let insertionIndex = selectedFrameIndex + 1
        design.frames.insert(design.frames[selectedFrameIndex], at: insertionIndex)
        selectedFrameIndex = insertionIndex
    }

    private func deleteSelectedFrame() {
        guard design.frames.count > 1 else { return }
        pausePreview()
        design.frames.remove(at: selectedFrameIndex)
        selectedFrameIndex = min(selectedFrameIndex, design.frames.count - 1)
    }

    private func clearSelectedFrame() {
        let duration = design.frames[selectedFrameIndex].durationMs
        design.frames[selectedFrameIndex] = .blank(durationMs: duration)
    }

    private func togglePreviewPlayback() {
        if isPreviewPlaying {
            pausePreview()
        } else {
            previewStartedAt = Date()
            isPreviewPlaying = true
        }
    }

    private func pausePreview() {
        guard isPreviewPlaying else { return }
        previewElapsedMilliseconds = elapsedMilliseconds(at: Date())
        isPreviewPlaying = false
    }

    private func resetPreview() {
        previewElapsedMilliseconds = 0
        previewStartedAt = Date()
    }

    private func elapsedMilliseconds(at date: Date) -> Int {
        guard isPreviewPlaying else { return previewElapsedMilliseconds }
        return previewElapsedMilliseconds
            + max(0, Int(date.timeIntervalSince(previewStartedAt) * 1_000))
    }

    private func previewFrame(at date: Date) -> MatrixFrame {
        guard let animation = try? design.matrixAnimation() else {
            return renderedFrame(.blank())
        }
        return animation.frame(elapsedMilliseconds: elapsedMilliseconds(at: date))
    }

    private func renderedFrame(_ frame: AnimationDesignFrame) -> MatrixFrame {
        (try? frame.matrixFrame())
            ?? MatrixFrame(
                pixels: Array(repeating: .off, count: MatrixFrame.pixelCount),
                durationMilliseconds: 180
            )
    }

    private func exportAnimation() {
        do {
            let validated = try design.validated()
            design = validated
            exportDocument = AnimationDesignFileDocument(design: validated)
            isExporting = true
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }
}

private struct EditableMatrixGridView: View {
    @Binding var frame: AnimationDesignFrame
    let tool: AnimationPaintTool
    let paintColor: RGBPixel

    var body: some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 5),
            spacing: 12
        ) {
            ForEach(0..<MatrixFrame.pixelCount, id: \.self) { index in
                Button {
                    applyTool(at: index)
                } label: {
                    Circle()
                        .fill(pixelColor(at: index))
                        .overlay {
                            Circle()
                                .stroke(Color.primary.opacity(0.12), lineWidth: 1)
                        }
                        .shadow(
                            color: pixel(at: index) == .off ? .clear : pixelColor(at: index).opacity(0.5),
                            radius: 6
                        )
                        .aspectRatio(1, contentMode: .fit)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Row \(index / 5 + 1), column \(index % 5 + 1)")
                .accessibilityLabel("Row \(index / 5 + 1), column \(index % 5 + 1)")
                .accessibilityValue(pixel(at: index) == .off ? "Inactive" : pixel(at: index).hexString)
            }
        }
        .padding(20)
        .background(Color(red: 0.035, green: 0.037, blue: 0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Editable 5 by 5 matrix")
    }

    private func applyTool(at index: Int) {
        let row = index / 5
        let column = index % 5
        switch tool {
        case .paint:
            frame.rows[row][column] = paintColor == .off ? nil : paintColor.hexString
        case .erase:
            frame.rows[row][column] = nil
        }
    }

    private func pixel(at index: Int) -> RGBPixel {
        let color = frame.rows[index / 5][index % 5]
        return color.flatMap(RGBPixel.init(hexString:)) ?? .off
    }

    private func pixelColor(at index: Int) -> Color {
        let pixel = pixel(at: index)
        guard pixel != .off else {
            return Color(nsColor: .quaternaryLabelColor).opacity(0.18)
        }
        return Color(
            red: Double(pixel.red) / 255,
            green: Double(pixel.green) / 255,
            blue: Double(pixel.blue) / 255
        )
    }
}

private enum AnimationPaintTool: String, CaseIterable, Identifiable {
    case paint
    case erase

    var id: String { rawValue }

    var title: String {
        switch self {
        case .paint: "Paint"
        case .erase: "Erase"
        }
    }

    var symbolName: String {
        switch self {
        case .paint: "paintbrush.pointed"
        case .erase: "eraser"
        }
    }
}

private struct AnimationDesignFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    let design: AnimationDesignDocument

    init(design: AnimationDesignDocument) {
        self.design = design
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        design = try JSONDecoder().decode(AnimationDesignDocument.self, from: data).validated()
    }

    func fileWrapper(configuration _: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return FileWrapper(regularFileWithContents: try encoder.encode(design))
    }
}

#Preview("Animation Designer") {
    AnimationDesignerView()
}

#Preview("Editable Matrix") {
    EditableMatrixGridView(
        frame: .constant(.blank()),
        tool: .paint,
        paintColor: RGBPixel(red: 0, green: 120, blue: 255)
    )
    .frame(width: 360, height: 360)
    .padding()
}
