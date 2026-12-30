import AppKit
import SwiftUI

struct AboutView: View {
    let icon: NSImage
    let version: String
    let build: String
    let repository: URL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    init(icon: NSImage = NSApp.applicationIconImage,
         version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–",
         build: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–",
         repository: String = Bundle.main.object(forInfoDictionaryKey: "PhoneLinkUpdateRepository") as? String ?? "") {
        self.icon = icon
        self.version = version
        self.build = build
        let project = repository.isEmpty ? "ryanfer123/Phone-link" : repository
        self.repository = URL(string: "https://github.com")!.appending(path: project)
    }

    var body: some View {
        VStack(spacing: 0) {
            emblem
            Text("Phone Link")
                .font(.system(size: 29, weight: .bold, design: .rounded))
                .accessibilityAddTraits(.isHeader)
            Text("For Samsung Galaxy phones")
                .font(.headline).foregroundStyle(.secondary)
                .padding(.top, 3)
            Text("Designed and made by Ryan Fernandes")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .padding(.top, 20)
            Text("Version \(version) (build \(build))")
                .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                .textSelection(.enabled).padding(.top, 6)
            Divider().padding(.horizontal, 28).padding(.vertical, 18)
            links
            Text("Independent software for macOS. Unaffiliated with Microsoft or Samsung.")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: 300).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 15)
        }
        .multilineTextAlignment(.center)
        .padding(.bottom, 22)
        .frame(width: 412)
        .background(alignment: .top) {
            LinearGradient(colors: [.blue.opacity(0.13), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 190).ignoresSafeArea()
        }
        .onAppear { appeared = true }
    }

    private var emblem: some View {
        ZStack {
            ForEach(0..<3) { ring in
                Ellipse()
                    .stroke(LinearGradient(colors: [.indigo, .cyan, .mint], startPoint: .leading, endPoint: .trailing),
                            lineWidth: 1)
                    .opacity(0.34 - Double(ring) * 0.07)
                    .frame(width: 166 + CGFloat(ring) * 54, height: 70 + CGFloat(ring) * 11)
                    .rotationEffect(.degrees((appeared || reduceMotion ? -14 : -4) + Double(ring) * 5))
            }
            Circle().fill(.teal.gradient).frame(width: 8).offset(x: 109, y: -29)
            Circle().fill(.indigo.gradient).frame(width: 6).offset(x: -79, y: 28)
            Image(nsImage: icon).resizable().interpolation(.high).scaledToFit()
                .frame(width: 102, height: 102)
                .shadow(color: .indigo.opacity(0.16), radius: 8, y: 6)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.86)
        }
        .frame(height: 122)
        .padding(.top, 12)
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: appeared)
        .accessibilityHidden(true)
    }

    private var links: some View {
        HStack(spacing: 16) {
            Link(destination: repository) { Text(verbatim: "GitHub") }
            Link("Releases", destination: repository.appending(path: "releases"))
            Link("Report an Issue", destination: repository.appending(path: "issues"))
            Menu("Licenses") {
                Link("License", destination: repository.appending(path: "blob/HEAD/LICENSE"))
                Link("Credits", destination: URL(string: "#license-and-credits", relativeTo: repository)!.absoluteURL)
                Link("File sharing licenses", destination: repository.appending(path: "blob/HEAD/gui/mac/PhoneLink/HomeShare-Licenses.txt"))
            }
            .menuStyle(.borderlessButton).fixedSize()
        }
        .font(.callout.weight(.medium))
    }
}
