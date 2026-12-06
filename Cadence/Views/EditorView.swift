import PhotosUI
import SwiftUI

struct EditorView: View {
    let activity: Activity
    /// Starts from the last look used, so a favorite design carries over between runs.
    @State private var options: GraphicOptions
    @State private var photoItem: PhotosPickerItem?
    @State private var rendered: RenderedGraphic?
    @State private var dragStart: CGSize?
    @State private var pinchStart: CGFloat?
    @State private var showsPhotoHint = false
    @AppStorage(DistanceUnit.storageKey) private var unit: DistanceUnit = .regionDefault

    init(activity: Activity) {
        self.activity = activity
        var options = GraphicOptions(look: .load())
        if activity.route.isEmpty {
            // No GPS (treadmill, track, manual): start on the design that doesn't need a route.
            options.template = .track
        } else if !GraphicTemplate.available(for: activity).contains(options.template) {
            options.template = .classic
        }
        _options = State(initialValue: options)
    }

    /// Height reserved for the preview, so the controls stay put when the size changes.
    private let previewHeight: CGFloat = 450

    /// Fits the preview into `previewHeight` and the screen width.
    private var previewScale: CGFloat {
        let size = options.size.designSize
        return min(previewHeight / size.height, 340 / size.width)
    }

    /// The options as drawn: the editor's choices plus the unit from settings.
    private var current: GraphicOptions {
        var options = options
        options.unit = unit
        return options
    }

    var body: some View {
        VStack(spacing: 0) {
            preview
                .frame(height: previewHeight)
                .padding(.top, 8)
                .padding(.bottom, 10)
            HStack {
                photoControl
                Spacer()
                sizeMenu
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            controls
            Spacer(minLength: 0)
        }
        .background(Theme.ground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 1) {
                    Text(activity.name).font(.system(size: 16, weight: .semibold))
                    Text("\(Format.day(activity.startDateLocal)) · \(Format.distance(activity.distance, unit)) \(unit.symbol)")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Next") {
                    if let image = GraphicRenderer.render(activity, options: current) {
                        rendered = RenderedGraphic(image: image)
                    }
                }
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background(Theme.accent, in: .capsule)
            }
        }
        .navigationDestination(item: $rendered) { graphic in
            ShareView(activity: activity, graphic: graphic)
        }
        .onChange(of: photoItem) { _, item in
            Task { await loadPhoto(item) }
        }
        .onChange(of: options.look) { _, look in look.save() }
        .onChange(of: options.size) { move(to: options.photoOffset) }
    }

    private var preview: some View {
        let size = options.size.designSize
        return GraphicCanvas(activity: activity, options: current)
            .scaleEffect(previewScale)
            .frame(width: size.width * previewScale, height: size.height * previewScale)
            .contentShape(.rect)
            .gesture(photoGesture, isEnabled: options.background != nil)
            .clipShape(.rect(cornerRadius: 16))
            .shadow(color: .black.opacity(0.45), radius: 16, y: 12)
            .overlay {
                if showsPhotoHint {
                    Text("Drag to move · pinch to zoom")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background(.black.opacity(0.6), in: .capsule)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Graphic preview")
            .accessibilityActions {
                if options.background != nil {
                    Button("Zoom photo in") { zoom(to: options.photoScale * 1.25) }
                    Button("Zoom photo out") { zoom(to: options.photoScale / 1.25) }
                    Button("Reset photo position") { resetFraming() }
                }
            }
    }

    /// Drag moves the photo and pinch zooms it; both stay inside the photo's edges.
    private var photoGesture: some Gesture {
        SimultaneousGesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    let start = dragStart ?? options.photoOffset
                    dragStart = start
                    move(to: CGSize(width: start.width + value.translation.width / previewScale,
                                    height: start.height + value.translation.height / previewScale))
                }
                .onEnded { _ in dragStart = nil },
            MagnifyGesture()
                .onChanged { value in
                    let start = pinchStart ?? options.photoScale
                    pinchStart = start
                    zoom(to: start * value.magnification)
                }
                .onEnded { _ in pinchStart = nil }
        )
    }

    private func move(to offset: CGSize) {
        guard let image = options.background else { return }
        options.photoOffset = PhotoFraming.clampedOffset(offset, image: image.size, scale: options.photoScale,
                                                         in: options.size.designSize)
    }

    private func zoom(to scale: CGFloat) {
        let range = PhotoFraming.scaleRange
        options.photoScale = min(max(scale, range.lowerBound), range.upperBound)
        move(to: options.photoOffset)
    }

    private func resetFraming() {
        options.photoScale = 1
        options.photoOffset = .zero
    }

    private var controls: some View {
        VStack(spacing: 12) {
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(GraphicTemplate.available(for: activity)) { template in
                            TemplateButton(template: template, isOn: options.template == template) {
                                options.template = template
                            }
                            .id(template)
                        }
                    }
                }
                .contentMargins(.horizontal, 16, for: .scrollContent)
                .scrollIndicators(.hidden)
                // Brings the chosen design into view, e.g. Track picked for a run without GPS.
                .task {
                    // After the first layout pass, or the strip has no width to scroll yet.
                    try? await Task.sleep(for: .milliseconds(100))
                    reader.scrollTo(options.template, anchor: .center)
                }
            }
            HStack(spacing: 4) {
                RowLabel("Color")
                Spacer(minLength: 0)
                ForEach(GraphicStyle.allCases) { style in
                    StyleSwatch(style: style, isOn: options.style == style) { options.style = style }
                }
            }
            .padding(.horizontal, 16)
            HStack(spacing: 8) {
                RowLabel("Show")
                StatToggle(title: "Time", isOn: $options.showTime)
                StatToggle(title: "Pace", isOn: $options.showPace)
                StatToggle(title: "Elevation", isOn: $options.showElevation)
            }
            .padding(.horizontal, 16)
        }
    }

    /// "Add photo", or a menu to change, reframe or remove the one chosen.
    @ViewBuilder private var photoControl: some View {
        if options.background == nil {
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Add photo", systemImage: "photo").modifier(ControlChip())
            }
        } else {
            Menu {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Choose another photo", systemImage: "photo.on.rectangle")
                }
                Button("Reset position", systemImage: "arrow.counterclockwise") { resetFraming() }
                    .disabled(options.photoScale == 1 && options.photoOffset == .zero)
                Button("Remove photo", systemImage: "trash", role: .destructive) {
                    photoItem = nil
                    options.background = nil
                    resetFraming()
                }
            } label: {
                Label("Photo", systemImage: "photo").modifier(ControlChip())
            }
        }
    }

    private var sizeMenu: some View {
        Menu {
            Picker("Size", selection: $options.size) {
                ForEach(GraphicSize.allCases) { size in
                    Text("\(size.rawValue)  \(size.ratio)").tag(size)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "aspectratio")
                Text("\(options.size.rawValue) \(options.size.ratio)").monospacedDigit()
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold))
            }
            .modifier(ControlChip())
        }
        .accessibilityLabel("Size")
        .accessibilityValue("\(options.size.rawValue), \(options.size.ratio)")
    }

    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return }
        // Camera photos can be 48 MP; 3000 px on the long side still allows a 4× zoom crop
        // close to the export's resolution while keeping memory reasonable.
        let longSide = max(image.size.width, image.size.height)
        let factor = min(1, 3000 / longSide)
        let sized = factor < 1
            ? await image.byPreparingThumbnail(ofSize: CGSize(width: image.size.width * factor,
                                                              height: image.size.height * factor)) ?? image
            : image
        options.background = sized
        resetFraming()
        withAnimation { showsPhotoHint = true }
        try? await Task.sleep(for: .seconds(2.5))
        withAnimation { showsPhotoHint = false }
    }
}

struct RenderedGraphic: Identifiable, Hashable {
    let id = UUID()
    let image: UIImage

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

private struct TemplateButton: View {
    let template: GraphicTemplate
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Glyph(template: template)
                    .stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 26, height: 18)
                Text(template.rawValue).font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(isOn ? Theme.text : Theme.secondary)
            .frame(width: 76, height: 60)
            .background(Theme.surface, in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(isOn ? Theme.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// A tiny drawing of each template's layout.
    private struct Glyph: Shape {
        let template: GraphicTemplate

        func path(in r: CGRect) -> Path {
            var p = Path()
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
            switch template {
            case .classic:
                p.move(to: pt(0, 0.15)); p.addLine(to: pt(0.5, 0.15))
                p.move(to: pt(0, 0.5)); p.addLine(to: pt(1, 0.5))
                p.move(to: pt(0, 0.85)); p.addLine(to: pt(0.35, 0.85))
            case .route:
                p.move(to: pt(0, 0.85))
                p.addCurve(to: pt(0.55, 0.45), control1: pt(0.15, 0), control2: pt(0.4, 1))
                p.addCurve(to: pt(1, 0.6), control1: pt(0.7, 0), control2: pt(0.95, 0.1))
            case .splits:
                for (i, h) in [0.4, 0.65, 0.5, 0.9].enumerated() {
                    let x = 0.1 + CGFloat(i) * 0.27
                    p.move(to: pt(x, 1)); p.addLine(to: pt(x, 1 - h))
                }
            case .minimal:
                p.move(to: pt(0, 0.8)); p.addLine(to: pt(1, 0.8))
            case .headline:
                p.addRect(CGRect(origin: pt(0, 0), size: CGSize(width: r.width, height: r.height * 0.45)))
                p.move(to: pt(0, 0.72)); p.addLine(to: pt(0.6, 0.72))
                p.move(to: pt(0, 1)); p.addLine(to: pt(0.35, 1))
            case .stack:
                p.move(to: pt(0, 0)); p.addLine(to: pt(0, 1))
                for (y, end) in [(0.12, 0.85), (0.5, 0.65), (0.88, 0.75)] {
                    p.move(to: pt(0.25, y)); p.addLine(to: pt(end, y))
                }
            case .climb:
                p.move(to: pt(0, 1))
                for (x, y) in [(0.3, 0.5), (0.45, 0.7), (0.7, 0.12), (1, 0.6)] { p.addLine(to: pt(x, y)) }
            case .heart:
                p.move(to: pt(0, 0.6))
                for (x, y) in [(0.3, 0.6), (0.42, 0.05), (0.56, 1), (0.66, 0.6), (1, 0.6)] { p.addLine(to: pt(x, y)) }
            case .card:
                p.addRect(CGRect(origin: pt(0, 0), size: CGSize(width: r.width, height: r.height * 0.55)))
                p.move(to: pt(0, 0.8)); p.addLine(to: pt(0.7, 0.8))
                p.move(to: pt(0, 1)); p.addLine(to: pt(0.4, 1))
            case .stamp:
                p.addEllipse(in: CGRect(origin: pt(0.62, 0), size: CGSize(width: r.height * 0.5, height: r.height * 0.5)))
                p.move(to: pt(0, 0.75)); p.addLine(to: pt(0.65, 0.75))
                p.move(to: pt(0, 1)); p.addLine(to: pt(1, 1))
            case .track:
                p.addRoundedRect(in: CGRect(origin: pt(0.1, 0.2), size: CGSize(width: r.width * 0.8, height: r.height * 0.6)),
                                 cornerSize: CGSize(width: r.height * 0.3, height: r.height * 0.3))
            }
            return p
        }
    }
}

/// Capsule for the photo and size buttons under the preview.
private struct ControlChip: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(Theme.surface, in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
    }
}

/// Small gray label at the start of a control row.
private struct RowLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(Theme.secondary)
            .frame(width: 42, alignment: .leading)
    }
}

/// A round sample of a color style: its background with a dot of its accent.
private struct StyleSwatch: View {
    let style: GraphicStyle
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(LinearGradient(colors: style.backdrop, startPoint: .top, endPoint: .bottom))
                .overlay(Circle().fill(style.accent).frame(width: 9, height: 9))
                .overlay(Circle().strokeBorder(.white.opacity(0.15), lineWidth: 1))
                .frame(width: 30, height: 30)
                .padding(3)
                .overlay(Circle().strokeBorder(isOn ? Theme.text : .clear, lineWidth: 2))
                .frame(width: 44, height: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(style.rawValue)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct StatToggle: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button(title) { isOn.toggle() }
            .buttonStyle(PillButtonStyle(isOn: isOn, minHeight: 44, fillsWidth: true))
            .accessibilityValue(isOn ? "Shown" : "Hidden")
    }
}
