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
                        sync.add(model.items.filter { model.selection.contains($0.id) })
                    } label: {
                        Label("Add to Drive", systemImage: "plus.circle")
                    }
                    .disabled(!sync.online || sync.copying)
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
            HStack(spacing: 6) {
                Image(systemName: sync.issue != nil ? "exclamationmark.triangle.fill" :
                        sync.busy ? "arrow.triangle.2.circlepath" : sync.enabled ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(sync.issue != nil ? Color.orange : sync.enabled ? Color.teal : Color.secondary)
                    .symbolEffect(.pulse, options: .repeating, isActive: sync.copying && !reduced)
                Text(sync.status).contentTransition(.opacity).lineLimit(1)
                if sync.remaining > 0 { Text("· \(sync.remaining) left").monospacedDigit() }
                Spacer()
                if cloud { Text("\(sync.items.count) in Drive").monospacedDigit() }
                else if model.selection.isEmpty { Text("Select older photos to add them").lineLimit(1) }
            }
            .font(.callout).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18).padding(.vertical, 13)
        .animation(reduced ? nil : .easeInOut(duration: 0.18), value: model.selection.isEmpty)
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
                .navigationSubtitle(model.selection.isEmpty ? subtitle : String(localized: "\(model.selection.count) Selected"))
        }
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
