import Foundation
import Testing
@testable import KitchenMateKit

private let household = UUID()
private let stamp: PGTimestamp = "2026-12-20T09:00:00+00:00"

@MainActor private func makeEngine() async -> (SyncEngine, InMemoryStore, FakeRemote) {
    let store = InMemoryStore(), remote = FakeRemote()
    await store.save(MirrorRecord(table: .households, id: household, fields: ["name": .string("H")], updatedAt: stamp))
    return (SyncEngine(store: store, remote: remote, sleep: { _ in try? await Task.sleep(for: .seconds(3600)) }), store, remote)
}

/// An entry row both on the device and on the server, so edits to it are accepted.
@discardableResult
private func seedEntry(
    _ store: InMemoryStore, _ remote: FakeRemote, item: UUID? = nil, text: String? = nil,
    count: Int = 1, state: String = "pending", ticked: Bool = false
) async -> UUID {
    let id = UUID()
    let fields: Fields = [
        "household_id": .string(household.uuidString),
        "item_id": item.map { .string($0.uuidString.lowercased()) } ?? .null,
        "unresolved_text": text.map { .string($0) } ?? .null,
        "buy_count": .number(Double(count)), "push_state": .string(state), "ticked": .bool(ticked),
        "quantity_last_sent": .null,
    ]
    await store.save(MirrorRecord(table: .groceryEntries, id: id, fields: fields, updatedAt: stamp))
    await remote.seed(.groceryEntries, RemoteRow(id: id, updatedAt: stamp, fields: fields))
    return id
}

private func seedSource(_ store: InMemoryStore, entry: UUID, kind: String, removed: Bool = false, amount: String? = nil) async {
    await store.save(MirrorRecord(table: .groceryEntrySources, id: UUID(), fields: [
        "entry_id": .string(entry.uuidString.lowercased()), "kind": .string(kind),
        "recipe_removed": .bool(removed), "amount_text": amount.map { .string($0) } ?? .null,
    ], updatedAt: stamp))
}

@MainActor @Test func entriesAreGroupedByWhatIsLeftToDoAndSortedByName() async throws {
    let (engine, store, remote) = await makeEngine()
    let milk = try await engine.createItem(named: "Milk")
    let apples = try await engine.createItem(named: "Apples")
    let eggs = try await engine.createItem(named: "Eggs")
    let bread = try await engine.createItem(named: "Bread")
    await seedEntry(store, remote, item: milk)
    await seedEntry(store, remote, item: apples, ticked: true)
    await seedEntry(store, remote, item: eggs, state: "sent")
    await seedEntry(store, remote, item: bread, state: "failed")
    await seedEntry(store, remote, text: "birthday candles")

    let list = await engine.groceryList()
    #expect(list.sections.map(\.section) == [.needsAttention, .ready, .sent])
    #expect(list.sections.map { $0.entries.map(\.name) } == [["birthday candles", "Bread"], ["Apples", "Milk"], ["Eggs"]])
}

@MainActor @Test func entriesCarryWhereTheyCameFrom() async throws {
    let (engine, store, remote) = await makeEngine()
    let entry = await seedEntry(store, remote, text: "saffron")
    await seedSource(store, entry: entry, kind: "cookidoo", amount: "1 pinch")
    let found = try #require(await engine.groceryList().entries.first)
    #expect(found.isFromCookidoo)
    #expect(!found.isFromRemovedRecipe)
    #expect(found.sources.map(\.amountText) == ["1 pinch"])
}

@MainActor @Test func addingTextThatNamesAnItemAddsThatItem() async throws {
    let (engine, _, remote) = await makeEngine()
    let milk = try await engine.createItem(named: "Milk")
    try await engine.addGroceryEntry(" Milks ")
    try await engine.addGroceryEntry("  party hats ")
    await #expect(throws: ItemError.emptyName) { try await engine.addGroceryEntry("  ") }

    let calls = await remote.calls(to: "add_grocery_entries")
    let entries = calls.compactMap { call -> Fields? in
        guard case .array(let rows)? = call["p_entries"], case .object(let row)? = rows.first else { return nil }
        return row
    }
    #expect(entries.count == 2)
    #expect(entries.first?["item_id"] == .string(milk.uuidString))
    #expect(entries.last?["text"] == .string("party hats"))
    #expect(entries.last?["item_id"] == nil)
    guard case .array(let sources)? = entries.first?["sources"], case .object(let source)? = sources.first else {
        Issue.record("no source"); return
    }
    #expect(source["kind"] == .string("manual"))
    #expect(source["id"] != nil) // so a retry cannot record it twice
}

@MainActor @Test func changingTheCountOfASentEntryMakesItPendingAgain() async throws {
    let (engine, store, remote) = await makeEngine()
    let id = await seedEntry(store, remote, text: "soap", state: "sent")
    await engine.setBuyCount(3, entry: id)
    var entry = try #require(await engine.groceryList().entries.first)
    #expect(entry.buyCount == 3 && entry.pushState == .pending)
    await engine.setBuyCount(99, entry: id)
    entry = try #require(await engine.groceryList().entries.first)
    #expect(entry.buyCount == 20)
    #expect(await remote.row(.groceryEntries, id)?.fields["buy_count"] == .number(20))
}

@MainActor @Test func tickingWorksOfflineAndDoesNotReopenASentEntry() async throws {
    let (engine, store, remote) = await makeEngine()
    let id = await seedEntry(store, remote, text: "soap", state: "sent")
    await remote.setOnline(false)
    await engine.setTicked(true, entry: id)
    let entry = try #require(await engine.groceryList().entries.first)
    #expect(entry.ticked && entry.pushState == .sent)
}

@MainActor @Test func removeUnusedClearsOnlyEntriesWhoseEveryRecipeWasRemoved() async throws {
    let (engine, store, remote) = await makeEngine()
    let unused = await seedEntry(store, remote, text: "a")
    await seedSource(store, entry: unused, kind: "recipe", removed: true)
    let shared = await seedEntry(store, remote, text: "b")
    await seedSource(store, entry: shared, kind: "recipe", removed: true)
    await seedSource(store, entry: shared, kind: "manual")
    await seedEntry(store, remote, text: "c") // no sources at all

    #expect(await engine.groceryList().unused.map(\.name) == ["a"])
    await engine.removeUnused()
    #expect(await engine.groceryList().entries.map(\.name) == ["b", "c"])
}

@MainActor @Test func resolvingAndDoneShoppingGoThroughTheServer() async throws {
    let (engine, _, remote) = await makeEngine()
    let entry = UUID(), item = UUID()
    try await engine.resolveEntry(entry, to: item)
    try await engine.doneShopping()
    #expect(await remote.calls(to: "resolve_grocery_entry") == [["p_entry": .string(entry.uuidString), "p_item": .string(item.uuidString)]])
    #expect(await remote.calls(to: "done_shopping").count == 1)
}

@MainActor @Test func doneShoppingWaitsForATickStillBeingSent() async throws {
    let (engine, store, remote) = await makeEngine()
    let id = await seedEntry(store, remote, text: "soap")
    await remote.setHoldWrites(true)
    let tick = Task { await engine.setTicked(true, entry: id) }
    while await store.outbox().isEmpty { await Task.yield() }
    let done = Task { try await engine.doneShopping() }
    for _ in 0..<50 { await Task.yield() }
    await remote.setHoldWrites(false)
    await tick.value
    try await done.value
    #expect(await remote.calls(to: "done_shopping").count == 1)
}

@MainActor @Test func unresolvedTextDifferingOnlyByPluralJoinsTheListedEntry() async throws {
    let (engine, store, remote) = await makeEngine()
    await seedEntry(store, remote, text: "party hat")
    try await engine.addGroceryEntry("Party hats!")
    let call = try #require(await remote.calls(to: "add_grocery_entries").first)
    guard case .array(let rows)? = call["p_entries"], case .object(let row)? = rows.first else {
        Issue.record("no entry"); return
    }
    #expect(row["text"] == .string("party hat"))
}

@MainActor @Test func confirmingAReviewAddsOnlyTickedRowsWithACookidooSourcePerLine() async throws {
    let (engine, store, remote) = await makeEngine()
    let oil = try await engine.createItem(named: "Olive oil")
    let salt = try await engine.createItem(named: "Salt")
    await engine.setUsuallyHave(true, item: salt)
    await seedEntry(store, remote, text: "party hat")
    var review = ReviewSheet(lines: CookidooList.parse("1 tbsp olive oil\n0.5 oz olive oil\n1 tsp salt\nParty hats"))
    review.setBuyCount(3, for: try #require(review.rows(in: await engine.itemCatalog()).first { $0.itemId == oil }))

    try await engine.addToGroceries(review, from: .cookidoo)
    try await engine.addToGroceries(review, from: .cookidoo)

    let calls = await remote.calls(to: "add_grocery_entries")
    #expect(calls.count == 2 && calls.first == calls.last) // a retry repeats the same source ids
    guard case .array(let values)? = calls.first?["p_entries"] else { Issue.record("no entries"); return }
    let rows = values.compactMap { value -> Fields? in if case .object(let row) = value { row } else { nil } }
    #expect(rows.count == 2)
    let text = try #require(rows.first { $0["item_id"] == nil })
    #expect(text["text"] == .string("party hat")) // the listed wording
    let entry = try #require(rows.first { $0["item_id"] == .string(oil.uuidString) })
    #expect(entry["count"] == .number(3))
    guard case .array(let sources)? = entry["sources"] else { Issue.record("no sources"); return }
    let fields = sources.compactMap { value -> Fields? in if case .object(let source) = value { source } else { nil } }
    #expect(fields.map { $0["amount_text"] } == [.string("1 tbsp"), .string("0.5 oz")])
    #expect(fields.allSatisfy { $0["kind"] == .string("cookidoo") })
    #expect(await remote.calls(to: "begin_send").isEmpty) // never Sends
}
