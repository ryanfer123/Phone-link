import ActivityKit
import Foundation

/// A Live Activity of the phone, as the app hands it to the extension that draws it. Every text is
/// written by the app, in its language.
@available(macOS 27.3, *)
struct PhoneLiveAttributes: ActivityAttributes {
    /// The app's id of what is live.
    let id: String

    struct ContentState: Codable, Hashable {
        var symbol: String
        var tint: Tint
        var title: String
        var detail: String
        /// Beside the symbol in the menu bar: the score, the percentage.
        var value: String
        /// 0–1, for what has an end.
        var progress: Double?
        var match: MatchScene?
        /// The album cover, a small JPEG.
        var cover: Data?
        /// What VoiceOver reads for the short forms.
        var spoken: String
    }

    enum Tint: String, Codable {
        case green, blue, pink, orange
    }
}
