import Foundation

/// One paragraph of the readable record the local model writes from a piece's transcripts (2026-10-28).
public struct CleanParagraph: Codable, Equatable, Sendable {
    /// "HH:mm" when it was said.
    public var time: String
    public var text: String
    /// The text has a number the transcripts do not have, or the model marked a word "[?]": show it as needing a check.
    public var needsCheck: Bool
    public init(time: String, text: String, needsCheck: Bool) { self.time = time; self.text = text; self.needsCheck = needsCheck }
}
