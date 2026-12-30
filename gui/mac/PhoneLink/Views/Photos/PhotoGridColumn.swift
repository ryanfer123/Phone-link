import PhoneLinkEngine
import PhoneLinkKit
import SwiftUI

/// The Photos section's column: the phone's recent photos as a grid, or the one state that keeps
/// them from showing, each with the single action that resolves it.
struct PhotoGridColumn: View {
    @Environment(PhotosModel.self) private var model
    @Environment(EngineController.self) private var controller

    @Environment(DrivePhotoSync.self) private var sync
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var cloud = false
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            libraryBar
            Divider()
            ZStack {
                if cloud {
                    DriveGallery()
                        .transition(reduced ? .opacity : .opacity.combined(with: .offset(x: 16)))
                } else {
                    content
                        .transition(reduced ? .opacity : .opacity.combined(with: .offset(x: -16)))
                        .onAppear { model.galleryEntered() }
                        .onDisappear { model.galleryLeft() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(reduced ? nil : .smooth(duration: 0.26), value: cloud)
        }
        .alert("Sync new photos to Google Drive?", isPresented: $confirm) {
            Button("Cancel", role: .cancel) {}
            Button("Start Sync") { sync.setEnabled(true) }
        } message: {
            Text("New images shared by Link to Windows, including screenshots and embedded location data, will go to My Drive → Phone Link → Photos. Drive may cache streamed files. Older photos stay manual. Deleting a photo on either side does not delete the other copy.")
        }
            .navigationTitle("Photos")
            .alert(
                model.prompt?.title ?? "",
                isPresented: Binding(get: { model.prompt != nil }, set: { if !$0 { model.prompt = nil } }),
                presenting: model.prompt
            ) { prompt in
                switch prompt {
                case let .confirmDelete(ids, _):
                    Button("Delete", role: .destructive) { model.confirmDelete(ids) }
                    Button("Cancel", role: .cancel) {}
                case .allowDeleting:
                    Button("Allow on Phone") { model.allowDeletingOnPhone() }
                    Button("Cancel", role: .cancel) {}
                case .failure:
                    Button("OK") {}
                }
            } message: { prompt in
                Text(prompt.message)
            }
            .onAppear {
                PhotosOpenWithApps.forget()
                sync.refresh()
            }
    }

    private var libraryBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Picker("Photo library", selection: $cloud) {
                    Text("Phone").tag(false)
                    Text("Google Drive").tag(true)
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 218)
                Spacer()
                if !cloud && !model.selection.isEmpty {
                    Button {
                        // How the add goes shows in the same line.
                        model.dismissSaveResult()
                        sync.add(model.items.filter { model.selection.contains($0.id) })
                    } label: {
                        Label("Add to Drive", systemImage: "plus.circle")
                    }
                    .disabled(!sync.canAdd)
                    .transition(.opacity)
                }
                Button {
                    if sync.enabled { sync.setEnabled(false) } else { confirm = true }
                } label: {
                    Label(sync.enabled ? "Stop Sync" : "Sync New Photos", systemImage: sync.enabled ? "pause.circle" : "arrow.triangle.2.circlepath")
                }
                .help("Sync new photos to My Drive")
                Menu {
                    Button("Check Now") { sync.refresh() }.disabled(sync.busy)
                    Button("Show in Finder") { sync.reveal() }.disabled(sync.folder == nil)
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Photo sync options")
            }
            VStack(spacing: 8) {
                if let progress = model.saveProgress {
                    saveLine(progress)
                } else if let result = shownSaveResult {
                    savedLine(result)
                }
                if showsSyncLine {
                    syncLine
                }
            }
            .font(.callout).foregroundStyle(.secondary)
            // A small button's height, so the photos stay put when one comes or goes.
            .frame(minHeight: 20)
        }
        .padding(.horizontal, 18).padding(.vertical, 13)
        .animation(reduced ? nil : .easeInOut(duration: 0.18), value: model.selection.isEmpty)
        .onChange(of: model.selection) { sync.dismissAddResult() }
        .onChange(of: sync.addResult) { _, result in
            guard let result else { return }
            AccessibilityNotification.Announcement(result.text).post()
        }
        .onChange(of: sync.issue) { _, issue in
            if let issue { AccessibilityNotification.Announcement(issue).post() }
        }
        // What came of an add is no news when the user comes back.
        .onDisappear { sync.dismissAddResult() }
        .onChange(of: model.saveResult) { _, result in
            if let result { AccessibilityNotification.Announcement(result.text).post() }
        }
    }

    /// How a save of several photos ended, on the tab it began on; photos on their way to Drive show in
    /// its place meanwhile.
    private var shownSaveResult: PhotosSaveResult? {
        cloud || sync.copying ? nil : model.saveResult
    }

    /// The Drive sync gives its line up to a save, unless it has a problem to tell of. The empty Drive tab
    /// says the problem itself, larger.
    private var showsSyncLine: Bool {
        if sync.issue != nil { return !(cloud && sync.items.isEmpty) }
        return model.saveProgress == nil && shownSaveResult == nil
    }

    /// The line's usual content: how the Drive sync is doing.
    private var syncLine: some View {
        HStack(spacing: 6) {
            Image(systemName: sync.issue != nil ? "exclamationmark.triangle.fill" :
                    sync.busy ? "arrow.triangle.2.circlepath" : sync.enabled || sync.addResult != nil ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(sync.issue != nil ? Color.orange : sync.enabled || sync.addResult != nil ? Color.teal : Color.secondary)
                .symbolEffect(.pulse, options: .repeating, isActive: sync.copying && !reduced)
            // A problem says what to do about it, which one line may not hold.
            Text(sync.status).contentTransition(.opacity).lineLimit(sync.issue == nil ? 1 : 3)
            if sync.remaining > 0 { Text("· \(sync.remaining) left").monospacedDigit() }
            Spacer()
            if sync.issue != nil {
                Button("Try Again") { sync.refresh() }.controlSize(.small).disabled(sync.busy)
            } else if cloud {
                if !sync.isFirstCheck { Text("\(sync.items.count) in Drive").monospacedDigit() }
            } else if model.selection.isEmpty, model.content == .gallery {
                Text("Select older photos to add them").lineLimit(1)
            }
        }
    }

    private func saveLine(_ progress: PhotosSaveProgress) -> some View {
        HStack(spacing: 10) {
            Text(progress.text).monospacedDigit().lineLimit(1)
            ProgressView(value: Double(progress.done), total: Double(progress.total))
                .accessibilityLabel(progress.text)
            Button("Stop") { model.cancelSave() }
                .controlSize(.small)
                .disabled(progress.isStopping)
        }
    }

    private func savedLine(_ result: PhotosSaveResult) -> some View {
        HStack(spacing: 6) {
            Image(systemName: result.stopped ? "stop.circle" : "checkmark.circle.fill")
                .foregroundStyle(result.stopped ? Color.secondary : Color.teal)
                .accessibilityHidden(true)
            Text(result.text).monospacedDigit().lineLimit(1)
            Spacer()
            if !result.files.isEmpty {
                Button("Show in Finder") { PhotosFilePanels.reveal(result.files) }.controlSize(.small)
            }
            Button { model.dismissSaveResult() } label: { Image(systemName: "xmark") }
                .buttonStyle(.borderless)
                .help("Dismiss")
                .accessibilityLabel("Dismiss")
        }
    }

    @ViewBuilder private var content: some View {
        switch model.content {
        case .nothing:
            Color.clear
        case .unavailable:
            ContentUnavailableView(
                "Photos Aren't Available",
                systemImage: "photo.on.rectangle",
                description: Text("Link to Windows on \(phoneName) doesn't share photos with this Mac.")
            )
        case .turnedOff:
            ContentUnavailableView {
                Label("Photos Are Off on This Mac", systemImage: "photo.on.rectangle")
            } description: {
                Text("Turn on Photos to see recent photos from \(phoneName).")
            } actions: {
                Button("Turn On") { model.turnOn() }
                    .buttonStyle(.borderedProminent)
            }
        case .needsPhoneAccess:
            ContentUnavailableView {
                Label("Allow Photo Access on Your Phone", systemImage: "photo.on.rectangle.angled")
            } description: {
                Text("Recent photos from \(phoneName) appear here after you allow access on the phone.")
            } actions: {
                Button("Send Request to Phone") { model.requestPhotoAccess() }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.requestPending)
            }
        case .empty where model.state?.fullAccessReminder == true:
            // The phone shares only the photos the user picked, and none so far.
            ContentUnavailableView {
                Label("No Photos", systemImage: "photo.on.rectangle")
            } description: {
                Text("Phone Link can see only some of your photos.")
            } actions: {
                Button("Allow Full Access") { model.requestFullAccess() }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.requestPending)
            }
            .navigationSubtitle(subtitle)
        case .empty:
            ContentUnavailableView(
                "No Photos",
                systemImage: "photo.on.rectangle",
                description: Text("Recent photos from \(phoneName) appear here.")
            )
            .navigationSubtitle(subtitle)
        case .gallery:
            PhotosGrid()
                .navigationSubtitle(gallerySubtitle)
        }
    }

    /// One selected photo's name and date, or how many are selected.
    private var gallerySubtitle: String {
        let selected = model.selectedIDs
        guard let id = selected.first else { return subtitle }
        guard selected.count == 1, let item = model.items.first(where: { $0.id == id }) else {
            return String(localized: "\(selected.count) Selected")
        }
        return item.photo.details
    }

    private var subtitle: String {
        model.state?.syncing == true ? String(localized: "Syncing…") : String(localized: "Recent photos on \(phoneName)")
    }

    private var phoneName: String {
        controller.phone?.name ?? String(localized: "your phone")
    }
}

/// The full-access reminder: the phone shares only the photos the user picked. One line above the
/// grid, gone once dismissed until the next connection.
struct PhotosFullAccessNotice: View {
    @Environment(PhotosModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            Text("Phone Link can see only some of your photos.")
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Button("Not Now") { model.dismissFullAccessReminder() }
            Button("Allow Full Access") { model.requestFullAccess() }
                .disabled(model.requestPending)
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
