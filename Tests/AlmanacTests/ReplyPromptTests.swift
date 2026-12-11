import Testing
@testable import AlmanacCore

@Test func replyPromptUsesTheDevelopersOwnRepliesAsModels() {
    func r(_ id: String, _ reply: String?) -> Review {
        Review(id: id, appId: "a", rating: 5, title: "T\(id)", body: "B\(id)", reviewer: "x", territory: "US", created: "2026-12-01", response: reply)
    }
    let p = ReplyPrompt.instructions(language: "English", brief: true, examples: [r("1", "Thanks a lot! :)"), r("2", nil)] + (3...20).map { r("\($0)", "R\($0)") })
    #expect(p.contains("Reply: Thanks a lot! :)"))
    #expect(!p.contains("TB2") && !p.contains("T2."))
    #expect(p.components(separatedBy: "\nReply: ").count - 1 == ReplyPrompt.exampleCount)
    #expect(p.contains("One sentence"))
}
