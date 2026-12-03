import Testing
@testable import AlmanacCore

@Test func nameAndSubtitleSplitIntoSearchWords() {
    #expect(KeywordRanks.titleTerms(name: "Aura: Self-Hosted Music", subtitle: "Navidrome & Subsonic Player", keywords: "music,alac")
        == ["aura", "self", "hosted", "navidrome", "subsonic", "player"])
    #expect(KeywordRanks.titleTerms(name: "The App for You", subtitle: "Lyrics", keywords: "") == ["lyrics"])
}
