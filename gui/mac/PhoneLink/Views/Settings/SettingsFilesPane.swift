import PhoneLinkKit
import SwiftUI

/// Files: the phone's storage in the Finder, whether this phone is offered when files are sent from
/// this Mac, and where the files the phone sends are saved.
struct SettingsFilesPane: View {
    @Environment(FileTransferModel.self) private var model
    @Environment(PhoneFilesModel.self) private var phoneFiles
    @State private var choosingFolder = false
    @State private var drive = GoogleDriveDestination.Availability.none

    var body: some View {
        @Bindable var model = model
        Form {
            if model.settings == nil {
                SettingsUnavailableNote()
            }
            PhoneFilesSection()
            if model.showsShareToggle {
                Section {
                    Toggle(isOn: $model.shareEnabled) {
                        Text("Send files to this phone")
                        Text("Offer this phone when you send files from this Mac")
                    }
                }
            }
            if let folder = model.receivedFilesFolder {
                Section {
                    LabeledContent {
                        HStack {
                            Button("Open Folder") { model.openReceivedFilesFolder() }
                            if drive == .ready, !model.usesGoogleDrive {
                                Menu("Change") {
                                    Button("Use Google Drive") { model.useGoogleDrive() }
                                    Button("Choose Folder…") { choosingFolder = true }
                                }
                                .fixedSize()
                            } else {
                                Button("Change…") { choosingFolder = true }
                            }
                        }
                    } label: {
                        Text("Save received files to")
                        Text(model.usesGoogleDrive ? "Google Drive › " + folder.lastPathComponent : folder.path(percentEncoded: false).replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                } footer: {
                    if !model.usesGoogleDrive { driveNote }
                }
            } else if model.settings != nil {
                Section {
                    LabeledContent {
                        HStack {
                            if drive == .ready {
                                Button("Use Google Drive") { model.useGoogleDrive() }
                            }
                            Button("Choose Folder…") { choosingFolder = true }
                        }
                    } label: {
                        Text("Save received files to")
                        Text("Choose where to save new files from your phone.")
                    }
                } footer: {
                    driveNote
                }
            }
        }
        .settingsPaneForm()
        .onAppear {
            model.reload()
            phoneFiles.reload()
            drive = GoogleDriveDestination.availability()
        }
        // Drive can be set up while the pane is open.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            drive = GoogleDriveDestination.availability()
        }
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case let .success(folder) = result {
                model.changeReceivedFilesFolder(to: folder)
            }
        }
        .alert(model.failure?.title ?? "", isPresented: failurePresented, presenting: model.failure) { _ in
        } message: { failure in
            Text(failure.message)
        }
    }

    /// Drive is on this Mac, but which of its folders to use is not clear: the user chooses it.
    @ViewBuilder private var driveNote: some View {
        if drive == .needsChoice {
            Text("To save to Google Drive, open Google Drive for desktop, then choose a folder in My Drive.")
                .foregroundStyle(.secondary)
        }
    }

    private var failurePresented: Binding<Bool> {
        Binding(get: { model.failure != nil }, set: { if !$0 { model.failure = nil } })
    }
}
