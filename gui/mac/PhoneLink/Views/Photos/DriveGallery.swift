import PhoneLinkKit
import SwiftUI

struct DriveGallery: View {
    @Environment(DrivePhotoSync.self) private var sync
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @State private var selected: DrivePhoto?
    @AppStorage("drivePhotoSize") private var size = 150.0

    /// The start of the photo's month; `distantPast` for one without a date, whose group comes last.
    private func month(_ item: DrivePhoto) -> Date {
        guard let date = item.knownDate else { return .distantPast }
        return Calendar.current.dateInterval(of: .month, for: date)?.start ?? date
    }

    var body: some View {
        ZStack {
            if sync.items.isEmpty, sync.isFirstCheck {
                ProgressView().accessibilityLabel("Checking Drive…")
            } else if sync.items.isEmpty, let issue = sync.issue {
                ContentUnavailableView {
                    Label("Google Drive Needs Attention", systemImage: "exclamationmark.icloud")
                } description: {
                    Text(issue)
                } actions: {
                    Button("Try Again") { sync.refresh() }.disabled(sync.busy)
                }
            } else if sync.items.isEmpty {
                ContentUnavailableView {
                    VStack(spacing: 8) {
                        AlbumArtwork()
                        Text("Your Drive library").font(.title2.bold())
                    }
                } description: {
                    Text(sync.enabled ? "New photos will appear here when your phone connects. Select older photos in Phone and choose Add to Drive." :
                            "Turn on sync for new photos or select photos in Phone and choose Add to Drive.")
                }
            } else {
                timeline
                    .allowsHitTesting(selected == nil)
                    .accessibilityHidden(selected != nil)
            }
            if let selected {
                DriveViewer(items: sync.items, current: selected, select: { self.selected = $0 })
                    .transition(reduce ? .identity : .opacity.combined(with: .scale(scale: 0.965)))
                    .zIndex(1)
            }
        }
        .animation(reduce ? nil : .smooth(duration: 0.25), value: selected == nil)
        .onChange(of: sync.items) { _, list in
            if let selected, !list.contains(selected) { self.selected = nil }
        }
        .onAppear { sync.refresh() }
    }

    private var timeline: some View {
        let groups = Dictionary(grouping: sync.items) { month($0) }
        let months = groups.keys.sorted(by: >)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(months, id: \.self) { date in
                    HStack {
                        Group {
                            if date == .distantPast {
                                Text("No Date")
                            } else {
                                Text(date, format: .dateTime.month(.wide).year())
                            }
                        }
                        .font(.title2.bold())
                        Spacer()
                        if date == months.first {
                            Image(systemName: "square.grid.3x3").foregroundStyle(.secondary)
                            Slider(value: $size, in: 100...220, step: 20)
                                .frame(width: 92).controlSize(.small).accessibilityLabel("Thumbnail size")
                            Image(systemName: "square.grid.2x2").foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 8)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: size), spacing: PhotosGrid.spacing)], spacing: PhotosGrid.spacing) {
                        ForEach(groups[date] ?? []) { item in
                            Button { selected = item } label: {
                                Color.clear.aspectRatio(1, contentMode: .fit)
                                    .overlay { DriveImage(item: item, full: false) }
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder((scheme == .dark ? Color.white : .black).opacity(0.10))
                                    }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(PhotoPressStyle())
                            .help(item.title)
                            .accessibilityHint("")
                            .accessibilityLabel(item.title)
                            .modifier(DrivePhotoActions(item: item))
                        }
                    }
                }
            }
            .padding(.horizontal, PhotosGrid.margin).padding(.vertical, 10)
        }
    }
}

/// The file actions of a photo in Drive, wherever it shows: its context menu, and dragging its file out.
/// None reads the file here, which for one Drive has not downloaded would wait for the network; whoever
/// receives it does. There is no Delete: the album is the user's copy.
struct DrivePhotoActions: ViewModifier {
    let item: DrivePhoto

    func body(content: Content) -> some View {
        content
            .contextMenu { DrivePhotoMenu(item: item) }
            .onDrag { NSItemProvider(object: item.url as NSURL) }
    }
}

struct DrivePhotoMenu: View {
    let item: DrivePhoto

    var body: some View {
        Button("Open") { PhotosFilePanels.open(item.url) }
        Divider()
        Button("Copy") { PhotosFilePanels.copy([item.url]) }
        Button("Share…") {
            PhotosFilePanels.share(files: [item.url], anchor: .pointer(in: NSApp.keyWindow))
        }
        Divider()
        Button("Show in Finder") { PhotosFilePanels.reveal([item.url]) }
    }
}

private struct PhotoPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed && !reduce ? 0.96 : 1)
            .animation(reduce ? nil : .snappy(duration: 0.16), value: configuration.isPressed)
    }
}

/// Only visible cells decode through ImageIO. Drop the in-memory image on exit.
private struct DriveImage: View {
    @Environment(DrivePhotoSync.self) private var sync
    @Environment(\.accessibilityReduceMotion) private var reduce
    let item: DrivePhoto
    let full: Bool
    var thumbnailPixels = 440
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable().aspectRatio(contentMode: full ? .fit : .fill)
                    .transition(.opacity)
            } else if failed {
                Image(systemName: "exclamationmark.icloud").font(.title)
                    .accessibilityLabel("Couldn’t load photo")
            } else {
                Rectangle().fill(.quaternary)
                ProgressView().controlSize(.small)
            }
        }
        .animation(reduce ? nil : .easeOut(duration: 0.18), value: image != nil)
        .task(id: item.id) {
            image = nil
            failed = false
            do {
                let value = try await sync.album.image(item, pixels: full ? 4096 : thumbnailPixels)
                if !Task.isCancelled { image = value }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .onDisappear { image = nil }
    }
}

private struct DriveViewer: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    let items: [DrivePhoto]
    let current: DrivePhoto
    let select: (DrivePhoto?) -> Void
    @State private var zoom = 1.0
    @FocusState private var focused: Bool

    private var index: Int { items.firstIndex(of: current) ?? 0 }
    private func move(_ distance: Int) {
        let next = index + distance
        if items.indices.contains(next) {
            zoom = 1
            select(items[next])
        }
    }

    private var filmstrip: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 4) {
                    ForEach(items) { item in
                        let active = item == current
                        Button {
                            zoom = 1
                            select(item)
                            focused = true
                        } label: {
                            Color.clear.frame(width: 44, height: 44)
                                .overlay { DriveImage(item: item, full: false, thumbnailPixels: 100) }
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .padding(2)
                                .overlay {
                                    if active { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 2) }
                                }
                        }
                        .id(item.id)
                        .buttonStyle(PhotoPressStyle())
                        .help(item.title)
                        .accessibilityHint("")
                        .accessibilityLabel(item.title)
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .modifier(DrivePhotoActions(item: item))
                    }
                }
            }
            .frame(height: 52)
            .scrollIndicators(.hidden)
            .onAppear { reader.scrollTo(current.id, anchor: .center) }
            .onChange(of: current.id) { _, id in
                withAnimation(reduce ? nil : .smooth(duration: 0.22)) { reader.scrollTo(id, anchor: .center) }
            }
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button { select(nil) } label: { Label("Library", systemImage: "chevron.left") }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Text(current.title)
                    .font(.headline).lineLimit(1)
                Spacer()
                Button { zoom = zoom > 1 ? 1 : 2 } label: {
                    Image(systemName: zoom > 1 ? "minus.magnifyingglass" : "plus.magnifyingglass")
                }.help("Zoom")
            }
            GeometryReader { proxy in
                ScrollView([.horizontal, .vertical]) {
                    DriveImage(item: current, full: true)
                        .frame(width: proxy.size.width * zoom, height: proxy.size.height * zoom)
                        .id(current.id)
                        .transition(.opacity)
                        .onTapGesture(count: 2) { zoom = zoom > 1 ? 1 : 2 }
                        .modifier(DrivePhotoActions(item: current))
                }
                .scrollDisabled(zoom == 1)
                .animation(reduce ? nil : .smooth(duration: 0.22), value: zoom)
                .animation(reduce ? nil : .easeInOut(duration: 0.18), value: current.id)
            }
            if items.count > 1 {
                filmstrip
            }
            HStack(spacing: 22) {
                Button { move(-1) } label: { Image(systemName: "chevron.left") }
                    .disabled(index == 0).accessibilityLabel("Previous photo")
                Text("\(index + 1) of \(items.count)").monospacedDigit().foregroundStyle(.secondary)
                Button { move(1) } label: { Image(systemName: "chevron.right") }
                    .disabled(index + 1 >= items.count).accessibilityLabel("Next photo")
            }
        }
        .padding(16)
        .background(.background)
        .focusable().focusEffectDisabled().focused($focused)
        .onAppear { focused = true }
        .onKeyPress(.leftArrow) { move(-1); return .handled }
        .onKeyPress(.rightArrow) { move(1); return .handled }
        .onKeyPress(.escape) { select(nil); return .handled }
    }
}
