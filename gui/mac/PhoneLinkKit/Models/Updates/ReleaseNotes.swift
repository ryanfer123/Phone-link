import Foundation

/// A release's notes as the blocks the update window draws: the line structure of GitHub's Markdown
/// that release notes use. Inline Markdown (links, bold, code) stays in each block's text.
public struct ReleaseNotes: Equatable, Sendable {
    public enum Block: Equatable, Sendable {
        case heading(String, level: Int)
        /// A list item with its marker ("•", or a number as written); `depth` is 0 for the outermost list.
        case item(String, marker: String, depth: Int)
        case paragraph(String)
        /// The lines of a fenced code block.
        case code(String)
    }

    public let blocks: [Block]

    public init(_ markdown: String) {
        var blocks: [Block] = []
        /// The code block being read.
        var code: [String]?
        /// The next line of text goes on with the last block.
        var isOpen = false

        for line in markdown.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("```") {
                if let lines = code {
                    blocks.append(.code(lines.joined(separator: "\n")))
                    code = nil
                } else {
                    code = []
                }
                isOpen = false
            } else if code != nil {
                code?.append(String(line))
            } else if text.isEmpty || Self.isRuleOrComment(text) {
                isOpen = false
            } else if let heading = Self.heading(text) {
                blocks.append(heading)
                isOpen = false
            } else if let item = Self.item(text, indent: line.prefix { $0 == " " || $0 == "\t" }) {
                blocks.append(item)
                isOpen = true
            } else if isOpen, let last = blocks.popLast() {
                blocks.append(last.continued(with: text))
            } else {
                blocks.append(.paragraph(text))
                isOpen = true
            }
        }

        if let code { blocks.append(.code(code.joined(separator: "\n"))) }
        self.blocks = blocks
    }

    /// One to six `#`, a space, the text, and the `#` that may close it.
    private static func heading(_ line: String) -> Block? {
        guard let match = line.wholeMatch(of: /(#{1,6})\s+(.+?)(?:\s+#+)?/) else { return nil }
        return .heading(String(match.2), level: match.1.count)
    }

    /// A line that starts with `-`, `*`, `+` or a number and a space.
    private static func item(_ line: String, indent: Substring) -> Block? {
        guard let match = line.wholeMatch(of: /([-*+]|\d{1,9}[.)])\s+(.+)/) else { return nil }
        // Two spaces nest an item under a bullet, and three under a number: both one level here.
        let depth = indent.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) } / 2
        let marker = match.1.first?.isNumber == true ? String(match.1) : "•"
        return .item(String(match.2), marker: marker, depth: min(depth, 3))
    }

    /// `---` between parts, or GitHub's hidden comment above notes it wrote.
    private static func isRuleOrComment(_ line: String) -> Bool {
        line.wholeMatch(of: /(?:[-*_]\s*){3,}|<!--.*-->/) != nil
    }
}

private extension ReleaseNotes.Block {
    /// The block with a wrapped line's text after its own.
    func continued(with line: String) -> Self {
        switch self {
        case let .heading(text, level): .heading(text + " " + line, level: level)
        case let .item(text, marker, depth): .item(text + " " + line, marker: marker, depth: depth)
        case let .paragraph(text): .paragraph(text + " " + line)
        case let .code(text): .code(text + "\n" + line)
        }
    }
}
