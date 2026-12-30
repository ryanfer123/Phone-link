import Foundation
import PhoneLinkEngine

/// How the new-message composer reads addresses the user typed.
enum MessagesAddress {
    /// An address the user may enter as it is: a phone number (dial characters only, at least three
    /// digits) or an email address.
    static func isPlausible(_ text: String) -> Bool {
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if typed.contains("@") {
            let sides = typed.split(separator: "@", omittingEmptySubsequences: false)
            return sides.count == 2 && !sides[0].isEmpty && sides[1].contains(".") && !typed.contains(" ")
        }

        let dial = CharacterSet(charactersIn: "+0123456789 -().#*")
        return typed.unicodeScalars.allSatisfy(dial.contains) && digits(typed).count >= 3
    }

    /// Whether two addresses name the same recipient. The phone stores numbers in its own form (often
    /// E.164) while the user types the national one, so numbers match when, with leading zeros (a trunk
    /// prefix) dropped, the shorter of at least seven digits ends the longer — the longer may carry the
    /// country code. Other addresses match case-insensitively.
    static func same(_ a: String, _ b: String) -> Bool {
        let da = digits(a)
        let db = digits(b)

        if a.contains("@") || b.contains("@") || da.isEmpty || db.isEmpty {
            let trim = { (s: String) in s.trimmingCharacters(in: .whitespaces) }
            return trim(a).caseInsensitiveCompare(trim(b)) == .orderedSame
        }

        if da == db { return true }
        let ta = String(da.drop { $0 == "0" })
        let tb = String(db.drop { $0 == "0" })
        let (short, long) = ta.count <= tb.count ? (ta, tb) : (tb, ta)
        return short.count >= 7 && long.hasSuffix(short)
    }

    /// Whether two lists of addresses name the same people, in any order.
    static func sameRecipients(_ a: [String], _ b: [String]) -> Bool {
        guard a.count == b.count else { return false }
        var unmatched = b
        for address in a {
            guard let match = unmatched.firstIndex(where: { same(address, $0) }) else { return false }
            unmatched.remove(at: match)
        }
        return true
    }

    private static func digits(_ s: String) -> String {
        String(s.filter { $0.isASCII && $0.isNumber })
    }
}

enum MessagesSuggestions {
    /// `found` with the best matches for `query` first: names that start with it, then names with a word
    /// that does, then the rest (a match inside a word, or in the number); each in the order found.
    static func ranked(_ found: [ContactSuggestion], query: String) -> [ContactSuggestion] {
        let ranks = found.map { rank($0.name, query) }
        return (0...2).flatMap { rank in
            zip(found, ranks).filter { $0.1 == rank }.map(\.0)
        }
    }

    /// `found` without the repeats of a person's number: a phone can hold the same contact
    /// twice. A number under two names stays under both.
    static func distinct(_ found: [ContactSuggestion]) -> [ContactSuggestion] {
        found.reduce(into: []) { kept, suggestion in
            let repeated = kept.contains {
                $0.name.caseInsensitiveCompare(suggestion.name) == .orderedSame && MessagesAddress.same($0.number, suggestion.number)
            }
            if !repeated { kept.append(suggestion) }
        }
    }

    private static func rank(_ name: String, _ query: String) -> Int {
        if starts(name, with: query) { return 0 }
        let words = name.split { !$0.isLetter && !$0.isNumber }
        return words.contains { starts(String($0), with: query) } ? 1 : 2
    }

    private static func starts(_ text: String, with prefix: String) -> Bool {
        text.range(of: prefix, options: [.anchored, .caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current) != nil
    }
}

enum MessagesUnsent {
    /// The messages sent to new recipients, one group per set of recipients (`MessagesAddress.sameRecipients`),
    /// newest group first; each group's messages oldest first, as the engine lists them.
    static func groups(_ messages: [NewConversationMessage]) -> [MessagesUnsentConversation] {
        var groups: [MessagesUnsentConversation] = []
        for sent in messages {
            let addresses = sent.recipients.map(\.address)
            if let index = groups.firstIndex(where: { MessagesAddress.sameRecipients($0.addresses, addresses) }) {
                groups[index].messages.append(sent.message)
            } else {
                groups.append(MessagesUnsentConversation(recipients: sent.recipients, messages: [sent.message]))
            }
        }
        return groups.sorted { ($0.latest?.timestampMs ?? 0) > ($1.latest?.timestampMs ?? 0) }
    }
}

enum MessagesTextLimit {
    /// `text` cut to at most `maxUTF16` UTF-16 code units — the engine's count — at a character boundary.
    static func clamp(_ text: String, maxUTF16: Int?) -> String {
        guard let maxUTF16, text.utf16.count > maxUTF16 else { return text }
        var kept = ""
        var count = 0
        for character in text {
            count += character.utf16.count
            if count > maxUTF16 { break }
            kept.append(character)
        }
        return kept
    }
}

public enum MessagesTranscript {
    /// The transcript of `messages` (oldest first, as the engine lists them): a day and time before the
    /// first message, after every gap of over an hour and on every new day, and in a group the sender's
    /// name above each received message that starts a run of theirs.
    static func rows(_ messages: [Message], isGroup: Bool, time: MessagesTimeFormatter) -> [MessagesTranscriptRow] {
        var rows: [MessagesTranscriptRow] = []
        rows.reserveCapacity(messages.count)
        var previous: Message?
        // The day of the message before: asked of the calendar once a day, not for every message, as the
        // whole conversation is gone through each time it changes.
        var day: DateInterval?
        for message in messages {
            let date = MessagesTimeFormatter.date(ms: message.timestampMs)
            let isSameDay = day.map { $0.start <= date && date < $0.end } ?? false
            if !isSameDay { day = time.calendar.dateInterval(of: .day, for: date) }
            // A new stretch: over an hour after the message before it, or on another day.
            let startsBlock = previous.map { message.timestampMs - $0.timestampMs > 3_600_000 || !isSameDay } ?? true
            let separator = startsBlock ? time.separator(ms: message.timestampMs) : nil
            let continuesRun = !startsBlock && previous.map {
                $0.incoming && $0.groupEvent == nil && $0.contact.address == message.contact.address
            } == true
            let showsSender = isGroup && message.incoming && message.groupEvent == nil && !continuesRun

            rows.append(MessagesTranscriptRow(
                message: message,
                separator: separator,
                sender: showsSender ? MessagesFormat.name(message.contact) : nil,
                author: MessagesFormat.author(message)
            ))
            previous = message
        }
        return rows
    }

    /// The messages sent from this Mac whose send failed between two states of a transcript: not those
    /// that had failed before, nor any while there was nothing to compare with (a transcript just opened).
    public static func newlyFailed(from old: [MessagesTranscriptRow], to new: [MessagesTranscriptRow]) -> [MessagesTranscriptRow] {
        guard !old.isEmpty else { return [] }
        let failed = Set(old.filter(\.hasFailed).map(\.id))
        return new.filter { $0.hasFailed && !failed.contains($0.id) }
    }
}

/// What a transcript does when its messages change, so that a message arriving never takes the user
/// away from older ones they are reading.
public enum MessagesTranscriptMove: Equatable, Sendable {
    /// To the newest message at once: the transcript just opened.
    case jump
    /// To the newest message, animated.
    case follow
    /// Nowhere; a button offers the way down.
    case offer

    public init(isAtBottom: Bool, newestIsOutgoing: Bool, isFirstLoad: Bool) {
        self = if isFirstLoad {
            .jump
        } else if isAtBottom || newestIsOutgoing {
            .follow
        } else {
            .offer
        }
    }

    /// The move for a transcript that changed from `old` to `new`; `nil` when nothing newer came: older
    /// messages were loaded, a send changed its state, or the phone confirmed what this Mac sent.
    ///
    /// Messages being sent are listed last, so one received while a send waits is not the last row.
    public init?(from old: [MessagesTranscriptRow], to new: [MessagesTranscriptRow], isAtBottom: Bool) {
        guard let newest = new.last else { return nil }
        guard let last = old.last else {
            self.init(isAtBottom: isAtBottom, newestIsOutgoing: false, isFirstLoad: true)
            return
        }

        let known = Set(old.map(\.id))
        let changed = newest.id != last.id && !known.contains(newest.id)
        let sent = changed && newest.message.kind == .pendingSend
        // One above every message shown before is history that was loaded, not news.
        let oldest = new.firstIndex { $0.message.kind != .pendingSend && known.contains($0.id) }
        let received = new.lastIndex { $0.message.incoming }.map { index in
            !known.contains(new[index].id) && index > oldest ?? -1
        } ?? false

        guard sent || received || (changed && isAtBottom) else { return nil }
        self.init(isAtBottom: isAtBottom, newestIsOutgoing: sent, isFirstLoad: false)
    }
}
