import PhoneLinkKit
import SwiftUI

/// Overview's files: sending to the phone and what came from it side by side, then this Mac's home
/// folder for the phone to browse.
struct OverviewFiles: View {
    /// The phone is live, which sharing needs.
    let live: Bool
    let canSend: Bool
    let isSending: Bool
    /// Received files go to Google Drive.
    let drive: Bool
    /// The folder for received files; `nil` until one is chosen.
    let folder: String?
    let share: HomeShare
    let send: () -> Void
    let openFolder: () -> Void
    let configure: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Files").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            HStack(spacing: 10) {
                SendCard(canSend: canSend, isSending: isSending, send: send)
                receiveCard
            }
            .fixedSize(horizontal: false, vertical: true)
            HomeShareCard(live: live, share: share)
        }
    }

    private var receiveCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            FileCardHeader(title: "Receive from phone", symbol: drive ? "externaldrive.fill" : "arrow.down.doc.fill", color: .green) {
                if let folder {
                    HStack(spacing: 4) {
                        if drive { Text("Google Drive ›").layoutPriority(1) }
                        Text(verbatim: folder).truncationMode(.middle)
                    }
                    .lineLimit(1)
                } else {
                    Text("Choose where to save new files from your phone.").fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                if folder != nil {
                    Button("Open Folder", action: openFolder)
                    Button(action: configure) { Image(systemName: "slider.horizontal.3") }
                        .help("File Settings").accessibilityLabel("File Settings")
                } else {
                    Button("File Settings…", action: configure)
                }
            }
        }
        .modifier(FileCard())
    }
}

/// Files dropped on the card, or chosen with its button, go to the phone.
private struct SendCard: View {
    let canSend: Bool
    let isSending: Bool
    let send: () -> Void
    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FileCardHeader(title: "Send to phone", symbol: "arrow.up.doc.fill", color: .blue) {
                Text(canSend ? "Drop files here, or choose them." : "File transfer is currently unavailable.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button("Choose Files…", action: send).disabled(!canSend || isSending)
        }
        .modifier(FileCard(takesDrops: canSend, isTargeted: isTargeted))
        .modifier(PhoneFileDrop(isEnabled: canSend, isTargeted: $isTargeted))
    }
}

/// Sharing the home folder with the phone, and while it runs how to reach it.
private struct HomeShareCard: View {
    let live: Bool
    let share: HomeShare
    @State private var confirm = false
    @State private var revealed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                FileCardHeader(title: "Browse this Mac", symbol: "folder.fill.badge.person.crop", color: .teal) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Home folder · Read-only · 15 minutes")
                        if share.failed {
                            Text("Couldn’t start sharing. Check your local Wi-Fi connection and try again.").foregroundStyle(.orange)
                        } else if !share.running {
                            Text(live ? "Your phone opens it in Samsung My Files, over SFTP." : "A live phone connection is required.")
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if share.running {
                    if share.details == nil { ProgressView().controlSize(.small) }
                    Button("Stop Sharing", role: .destructive) { share.stop() }
                } else {
                    Button("Start Sharing…") { confirm = true }.disabled(!live)
                }
            }
            if let details = share.details {
                Divider()
                session(details)
            }
        }
        .modifier(FileCard())
        .onChange(of: share.running) { _, _ in revealed = false }
        .alert("Share your entire home folder?", isPresented: $confirm) {
            Button("Cancel", role: .cancel) {}
            Button("Start Sharing") { if live { share.start() } }
        } message: {
            Text("The first local device using the temporary password can read and download your files, including hidden and private files. Use trusted Wi-Fi and keep the password private. Sharing stops when you leave Overview, lock this Mac, disconnect or reach 15 minutes.")
        }
    }

    private func session(_ details: HomeShare.Details) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label {
                    Text("Sharing · Read-only")
                } icon: {
                    Image(systemName: "lock.fill").foregroundStyle(.teal)
                }
                .font(.headline)
                Spacer()
                Text(share.expiry, style: .timer).monospacedDigit().fixedSize()
            }
            Text("On your Galaxy, open My Files → Network storage → Add → SFTP. Compare the server fingerprint if prompted. Keep Overview open.")
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 18, verticalSpacing: 7) {
                row("Server") { Text(verbatim: details.address).monospaced() }
                row("Port") { Text(verbatim: String(details.port)).monospaced() }
                row("Username") { Text(verbatim: "galaxy").monospaced() }
                row("Password") {
                    HStack {
                        Text(verbatim: revealed ? details.password : "••••••••••••••••").monospaced().privacySensitive()
                        Button(revealed ? "Hide" : "Reveal") { revealed.toggle() }.controlSize(.small)
                    }
                }
                row("Fingerprint") { Text(verbatim: details.fingerprint).font(.caption.monospaced()) }
            }
        }
    }

    private func row(_ title: LocalizedStringKey, @ViewBuilder value: () -> some View) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            value()
        }
    }
}

/// A card's symbol, title and what there is to say about it.
private struct FileCardHeader<Detail: View>: View {
    let title: LocalizedStringKey
    let symbol: String
    let color: Color
    @ViewBuilder let detail: Detail

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                detail.font(.callout).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The surface of Overview's cards; dashed where files can be dropped, and tinted while they are over it.
private struct FileCard: ViewModifier {
    var takesDrops = false
    var isTargeted = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        content
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(isTargeted ? AnyShapeStyle(.tint.opacity(0.12)) : AnyShapeStyle(.primary.opacity(0.035)), in: shape)
            .overlay {
                if isTargeted {
                    shape.strokeBorder(.tint, lineWidth: 2)
                } else if takesDrops {
                    shape.strokeBorder(.primary.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                } else {
                    shape.strokeBorder(.primary.opacity(0.08))
                }
            }
            .contentShape(shape)
    }
}
