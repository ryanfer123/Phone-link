import AppKit
import PhoneLinkEngine
import PhoneLinkKit
import SwiftUI
import UniformTypeIdentifiers

/// The gallery: square thumbnails, cropped to fill, in the order the engine lists them. A click
/// selects one photo, Command-click adds or removes one, Shift-click or Shift with an arrow key selects
/// a range, Command-A selects all, and Escape or a click beside the photos clears the selection, as in
/// the Finder; double-click or Space opens Quick Look on the last photo clicked.
/// The toolbar's Save, Share and Delete and the Edit menu act on the selection, the context menu on
/// the selection when its photo is part of it, and a photo drags out as a file.
struct PhotosGrid: View {
    @Environment(PhotosModel.self) private var model
    @Environment(DrivePhotoSync.self) private var sync
    @State private var keyboard = PhotosGridKeyboard()

    var body: some View {
        GeometryReader { geometry in
            let columns = Self.columnCount(width: geometry.size.width - 2 * Self.margin)
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: 0) {
                        if model.state?.fullAccessReminder == true {
                            PhotosFullAccessNotice()
                        }
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: Self.spacing), count: columns),
                            spacing: Self.spacing
                        ) {
                            ForEach(model.items) { item in
                                cell(item)
                            }
                        }
                        .padding(.horizontal, Self.margin)
                        .padding(.vertical, 14)
                    }
                    // Down to the window's end, so a click below the last photo is beside the photos too.
                    .frame(minHeight: geometry.size.height, alignment: .top)
                    .background {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture(perform: clickBeside)
                            .accessibilityHidden(true)
                    }
                }
                .background {
                    PhotosKeyResponder(model: model, keyboard: keyboard, columns: columns, preview: model.preview)
                }
                .onChange(of: model.focus) { _, focus in
                    if let focus {
                        scroller.scrollTo(focus)
                    }
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                saveMenu
                Button {
                    PhotosFilePanels.share(model.selectedIDs, model: model, anchor: .pointer(in: keyboard.window))
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .help("Share")
                .disabled(model.selection.isEmpty)
                if model.state?.deleteAvailable == true {
                    Button {
                        model.delete(model.deletable(model.selectedIDs))
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .help("Delete from Phone")
                    .disabled(model.deletable(model.selectedIDs).isEmpty)
                }
            }
        }
    }

    /// Save: the button saves the selection (a folder is chosen once for several photos); its menu
    /// also saves every recent photo.
    private var saveMenu: some View {
        Menu {
            Button(model.selection.count > 1 ? "Save \(model.selection.count) Photos…" : "Save Photo…") {
                PhotosFilePanels.save(model.selectedIDs, model: model, window: keyboard.window)
            }
            // Several photos are saved one save at a time.
            .disabled(model.selection.isEmpty || (model.selection.count > 1 && model.saveProgress != nil))
            Button("Save All Photos…") {
                PhotosFilePanels.saveToFolder(model.items.map(\.id), model: model, window: keyboard.window)
            }
            .disabled(model.saveProgress != nil)
        } label: {
            Label("Save", systemImage: "square.and.arrow.down")
        } primaryAction: {
            if model.selection.isEmpty || (model.selection.count > 1 && model.saveProgress != nil) {
                NSSound.beep()
            } else {
                PhotosFilePanels.save(model.selectedIDs, model: model, window: keyboard.window)
            }
        }
        .help("Save the selected photos")
        .disabled(model.items.isEmpty)
    }

    /// A click as the Finder reads it: Command adds or removes the photo, Shift extends the range,
    /// and a plain click selects the photo alone. A Control-click opens the context menu, which
    /// selects the photo itself (`PhotosKeyView`).
    private func click(_ id: Int64) {
        let modifiers = NSEvent.modifierFlags
        if modifiers.contains(.control) {
            return
        } else if modifiers.contains(.command) {
            model.toggleSelection(id)
        } else if modifiers.contains(.shift) {
            model.extendSelection(to: id)
        } else {
            model.select(id)
        }
    }

    /// A click on no photo clears the selection; with Command or Shift, which add to it, it is a miss.
    private func clickBeside() {
        keyboard.focus()
        if NSEvent.modifierFlags.isDisjoint(with: [.command, .shift, .control]) {
            model.select(nil)
        }
    }

    private func cell(_ item: PhotosGridItem) -> some View {
        PhotosGridCell(item: item, selected: model.selection.contains(item.id))
            .id(item.id)
            .onAppear { model.itemAppeared(item.id) }
            .onDisappear {
                model.itemDisappeared(item.id)
                // A cell removed under a resting pointer gets no hover exit.
                keyboard.pointer(over: item.id, inside: false)
            }
            .onHover { keyboard.pointer(over: item.id, inside: $0) }
            // The single click is simultaneous with the double click, so selecting waits for no
            // double-click interval.
            .onTapGesture(count: 2) {
                keyboard.focus()
                model.openViewer(item.id)
            }
            .simultaneousGesture(TapGesture().onEnded {
                keyboard.focus()
                click(item.id)
            })
            .contextMenu {
                PhotosContextMenu(item: item, model: model, sync: sync, keyboard: keyboard)
            }
            .onDrag { dragProvider(item) }
            .help(item.photo.details)
            // The label says it already; a tooltip is read as well.
            .accessibilityHint("")
            .accessibilityAction { model.openViewer(item.id) }
            .accessibilityAction(named: Text(model.selection.contains(item.id) ? "Deselect" : "Select")) {
                model.toggleSelection(item.id)
            }
    }

    /// The photo as a file promise: its full image is fetched as the drag starts and written when
    /// the drop target asks for the file.
    private func dragProvider(_ item: PhotosGridItem) -> NSItemProvider {
        let provider = NSItemProvider()
        guard let pending = model.startFile(item.id, for: .dragOut) else { return provider }
        provider.suggestedName = pending.fileName

        provider.registerFileRepresentation(
            forTypeIdentifier: pending.contentType.identifier,
            fileOptions: [],
            visibility: .all
        ) { [model] completion in
            Task { @MainActor in
                if let file = await model.file(from: pending) {
                    completion(file.url, false, nil)
                } else {
                    completion(nil, false, CocoaError(.fileReadUnknown))
                }
            }
            return nil
        }

        return provider
    }

    static let spacing: CGFloat = 8
    /// Beside the photos, in line with the bar above them.
    static let margin: CGFloat = 18

    /// The fewest columns that keep cells at most 180 pt wide: from three columns on, cells are at
    /// least 120 pt (the narrowest main window leaves room for four of about 150 pt).
    static func columnCount(width: CGFloat) -> Int {
        max(1, Int(((width + spacing) / (180 + spacing)).rounded(.up)))
    }
}

/// One photo: its thumbnail cropped square, a neutral fill until it loads, the accent ring when
/// selected, a spinner while an action waits on the phone, dimmed while it is being deleted.
struct PhotosGridCell: View {
    let item: PhotosGridItem
    let selected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var hovered = false

    private static let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let thumbnail = item.thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    Rectangle().fill(.quaternary)
                }
            }
            .clipped()
            .overlay {
                if item.isBusy {
                    ProgressView().controlSize(.small)
                }
            }
            .overlay {
                if selected {
                    Self.shape.strokeBorder(Color.accentColor, lineWidth: 3)
                } else {
                    // Keeps the edge of a photo as light or dark as the window.
                    Self.shape.strokeBorder(.primary.opacity(0.10))
                }
            }
            .clipShape(Self.shape)
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.accentColor).font(.title2).padding(8)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .opacity(opacity)
            .scaleEffect(reduce ? 1 : selected ? 0.95 : hovered ? 0.98 : 1)
            .onHover { hovered = $0 }
            .animation(reduce ? nil : .snappy(duration: 0.22), value: selected)
            .animation(reduce ? nil : .smooth(duration: 0.18), value: hovered)
            .animation(reduce ? nil : .default, value: item.photo.deleteState)
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel(item.photo.details)
            .accessibilityAddTraits(selected ? [.isImage, .isSelected] : .isImage)
    }

    private var opacity: Double {
        switch item.photo.deleteState {
        case .none: 1
        case .deleting: 0.4
        case .deleted: 0
        }
    }
}

/// An item's context menu: most used first, Delete last and only when something can be deleted. It
/// acts on the selection when the item is part of it, otherwise on the item alone, and counts the
/// photos in its titles when there are several.
struct PhotosContextMenu: View {
    let item: PhotosGridItem
    let model: PhotosModel
    let sync: DrivePhotoSync
    let keyboard: PhotosGridKeyboard

    var body: some View {
        let targets = model.targets(clicked: item.id)
        let deletable = model.deletable(targets)
        if targets.count == 1 {
            Button("Open") { model.open(item.id) }
            PhotosOpenWithMenu(item: item, model: model, keyboard: keyboard)
        } else {
            Button("Open \(targets.count) Photos") {
                for id in targets {
                    model.open(id)
                }
            }
        }
        Divider()
        if targets.count == 1 {
            Button("Copy") { model.copy(item.id) }
            Button("Save As…") { PhotosFilePanels.saveAs(item.id, model: model, window: keyboard.window) }
        } else {
            Button("Copy \(targets.count) Photos") { model.copy(targets) }
            Button("Save \(targets.count) Photos…") {
                PhotosFilePanels.saveToFolder(targets, model: model, window: keyboard.window)
            }
            .disabled(model.saveProgress != nil)
        }
        Button("Add to Drive") {
            model.dismissSaveResult()
            sync.add(model.items.filter { targets.contains($0.id) })
        }
            .disabled(!sync.canAdd)
        Button("Share…") { PhotosFilePanels.share(targets, model: model, anchor: .pointer(in: keyboard.window)) }
        if !deletable.isEmpty {
            Divider()
            Button(targets.count == 1 ? "Delete…" : "Delete \(deletable.count) Photos…", role: .destructive) {
                model.delete(deletable)
            }
        }
    }
}

/// Open With: the default app for the photo's type, the other apps that open it, and Other… to pick
/// any app. A name that is no photo's or video's lists no app (opening it is refused).
struct PhotosOpenWithMenu: View {
    let item: PhotosGridItem
    let model: PhotosModel
    let keyboard: PhotosGridKeyboard

    var body: some View {
        Menu("Open With") {
            let apps = model.openWithContentType(of: item.id).map(PhotosOpenWithApps.apps(for:)) ?? []
            ForEach(apps) { app in
                Button {
                    model.open(item.id, with: app.url)
                } label: {
                    Label {
                        Text(app.isDefault ? String(localized: "\(app.name) (default)") : app.name)
                    } icon: {
                        Image(nsImage: app.icon)
                    }
                }
                if app.isDefault && apps.count > 1 {
                    Divider()
                }
            }
            if !apps.isEmpty {
                Divider()
            }
            Button("Other…") { PhotosFilePanels.chooseApp(item.id, model: model, window: keyboard.window) }
        }
    }
}
