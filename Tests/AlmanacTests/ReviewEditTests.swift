import Foundation
import Testing
@testable import AlmanacCore

private func emptyStore(_ path: String = FileManager.default.temporaryDirectory.appendingPathComponent("vane-reviews-\(UUID().uuidString).sqlite").path) throws -> Store {
    try Store(path: path)
}

private let app = "6818241470"
private let carplay = "Thank you! CarPlay is already in Aura :) Just connect your iPhone to the car and"
// LuckyRUS38 on Aura, as App Store Connect returned it before and after the edit (the edit has a new id).
private let before = Review(id: "00000196-661b-be03-7311-3c7b00000000", appId: app, rating: 4, title: "Add carplay support please!!!!",
                            body: "The best ever music player for self-hosted Navidrome.", reviewer: "LuckyRUS38", territory: "TR",
                            created: "2026-11-20", response: carplay, createdAt: "2026-11-20T03:10:00-08:00", responseDate: "2026-11-23T02:00:00-08:00")
private let after = Review(id: "00000196-661b-be03-755c-65ee00000000", appId: app, rating: 5, title: "Great and wonderful app with good support in dev",
                           body: "I will recommend this app for anyone.", reviewer: "LuckyRUS38", territory: "TR",
                           created: "2026-11-30", response: carplay, createdAt: "2026-11-30T06:44:19-08:00", responseDate: "2026-11-23T02:00:00-08:00")

@Test func editWithNewIdKeepsTheEarlierVersionAndFlagsTheReply() throws {
    let s = try emptyStore()
    try s.upsert(review: before)
    #expect(s.reviews(app).first?.needsReply == false)
    try s.upsert(review: after)
    let all = s.reviews(app)
    #expect(all.count == 1)
    let r = try #require(all.first)
    #expect(r.id == after.id && r.rating == 5 && r.edited)
    #expect(r.previous == [ReviewVersion(rating: 4, title: before.title, body: before.body, created: "2026-11-20")])
    #expect(r.replyIsStale && r.needsReply)
    // A new reply written after the edit answers it.
    try s.setResponse(review: r.id, "Thank you so much for updating your review!")
    let replied = try #require(s.reviews(app).first)
    #expect(!replied.replyIsStale && !replied.needsReply && replied.edited)
    // The next sync doesn't duplicate the history.
    try s.upsert(review: after)
    #expect(s.reviews(app).first?.previous.count == 1)
}

@Test func olderVersionArrivingLastDoesNotComeBack() throws {
    let s = try emptyStore()
    try s.upsert(review: after)
    try s.upsert(review: before)
    let all = s.reviews(app)
    #expect(all.map(\.id) == [after.id])
    #expect(all.first?.previous.map(\.rating) == [4])
}

@Test func sameIdWithNewContentKeepsTheOldContent() throws {
    let s = try emptyStore()
    try s.upsert(review: before)
    var edited = before
    edited.rating = 5; edited.body = "Now with CarPlay!"; edited.created = "2026-11-30"; edited.createdAt = "2026-11-30T06:44:19-08:00"
    try s.upsert(review: edited)
    let r = try #require(s.reviews(app).first)
    #expect(r.body == "Now with CarPlay!" && r.previous.map(\.body) == [before.body])
    #expect(r.replyIsStale)
}

@Test func otherReviewersAreNotMerged() throws {
    let s = try emptyStore()
    try s.upsert(review: before)
    var other = after
    other.reviewer = "Vieirabiel"; other.territory = "BR"
    try s.upsert(review: other)
    #expect(s.reviews(app).count == 2)
    #expect(s.reviews(app).allSatisfy { !$0.edited })
}

@Test func oldDatabaseIsMigratedWithoutLosingReviews() throws {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent("vane-old-\(UUID().uuidString).sqlite").path
    let db = try DB(path: path)
    try db.exec("""
    CREATE TABLE reviews(id TEXT PRIMARY KEY, app_id TEXT, rating INTEGER, title TEXT, body TEXT, reviewer TEXT, territory TEXT, created TEXT, response TEXT);
    INSERT INTO reviews VALUES('a','\(app)',4,'t','b','LuckyRUS38','TR','2026-11-20','reply');
    """)
    let s = try emptyStore(path)
    let r = try #require(s.reviews(app).first)
    #expect(r.id == "a" && r.response == "reply" && r.createdAt == nil && !r.needsReply)
    _ = try emptyStore(path) // opening twice is fine
}

@Test func reinstallingTheDemoOnAnotherDayIsNotAnEdit() throws {
    let s = try emptyStore()
    try DemoData.install(into: s, endingOn: "2026-11-30")
    try DemoData.install(into: s, endingOn: "2026-12-02")
    let all = s.apps().flatMap { s.reviews($0.id) }
    #expect(!all.isEmpty && !all.contains(where: \.edited))
}
