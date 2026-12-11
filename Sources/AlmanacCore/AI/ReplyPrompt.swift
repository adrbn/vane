import Foundation

/// What the assistant is told when it drafts a reply to a review: the developer's own past replies as the model,
/// plus the habits drawn from them (short, one concrete detail, first person, a friendly sign-off).
public enum ReplyPrompt {
    /// Past replies shown to the assistant, newest first.
    public static let exampleCount = 8

    public static func instructions(language: String, brief: Bool, examples: [Review]) -> String {
        var s = """
        Write a reply to this App Store review in \(language), as the developer, who builds the app alone: "I", not "we".
        \(brief ? "One sentence, two at most." : "Two or three short sentences at most.") Short beats complete.
        - Start with a plain thanks ("Thanks a lot!", "Thank you so much!"), or echo the reviewer's own words.
        - Pick ONE thing they mention (a feature, a bug, their setup) and answer it in a few words. Name one feature at most, never a list.
        - A bug or request: say plainly whether it's fixed, coming or noted. No hedging, no apology paragraph, no promise with a date.
        - Use a name only when the nickname is a real first name (Daniel, Marta). Never address them by a handle like "Adps06" or "dnraj93".
        - Casual, warm, no marketing words, no "Dear", no "we appreciate your feedback". A ":)" or a short sign-off ("Enjoy!", "Happy listening!") is fine.
        Return only the reply text.
        """
        let shown = examples.filter { !($0.response ?? "").isEmpty }.prefix(exampleCount)
        if !shown.isEmpty {
            s += "\n\nReplies the developer wrote before. Match their length and tone; don't reuse their sentences:\n"
            s += shown.map { "Review (\($0.rating)★): \($0.title). \($0.body)\nReply: \($0.response ?? "")" }.joined(separator: "\n\n")
        }
        return s
    }
}
