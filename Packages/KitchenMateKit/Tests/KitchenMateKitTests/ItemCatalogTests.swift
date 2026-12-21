import Foundation
import Testing
@testable import KitchenMateKit

private let household = UUID()

@MainActor private func makeEngine() async -> (SyncEngine, InMemoryStore, FakeRemote) {
    let store = InMemoryStore(), remote = FakeRemote()
    await store.save(MirrorRecord(table: .households, id: household, fields: ["name": .string("H")], updatedAt: "2026-12-15T09:00:00+00:00"))
    return (SyncEngine(store: store, remote: remote, sleep: { _ in try? await Task.sleep(for: .seconds(3600)) }), store, remote)
}

@MainActor @Test func creatingAnItemSavesItsNameAndThePhraseAsAliases() async throws {
    let (engine, _, remote) = await makeEngine()
    let id = try await engine.createItem(named: " Milk ", phrase: "Whole Milk!")
    let catalog = await engine.itemCatalog()
    #expect(catalog.items.map(\.name) == ["Milk"])
    #expect(catalog.aliases(of: id).map(\.phrase) == ["milk", "whole milk"])
    #expect(catalog.match("whole milks")?.id == id)
    #expect(catalog.match("oat milk") == nil)
    let sent = await remote.tables[.aliases]?.values.first?.fields["household_id"]
    #expect(sent == .string(household.uuidString))
}

@MainActor @Test func creatingAnItemWhoseNameAlreadyMatchesReusesIt() async throws {
    let (engine, _, _) = await makeEngine()
    let id = try await engine.createItem(named: "Waffles")
    let again = try await engine.createItem(named: "waffle", phrase: "eggo")
    #expect(again == id)
    #expect(await engine.itemCatalog().items.count == 1)
    #expect(await engine.itemCatalog().match("eggo")?.id == id)
}

@MainActor @Test func pickingAnItemSavesThePhraseOnceAndMovesATakenOne() async throws {
    let (engine, _, _) = await makeEngine()
    let milk = try await engine.createItem(named: "Milk")
    let cream = try await engine.createItem(named: "Cream")
    try await engine.saveAlias("half and half", for: milk)
    try await engine.saveAlias("Half-and-Half", for: cream)
    let catalog = await engine.itemCatalog()
    #expect(catalog.match("half and half")?.id == cream)
    #expect(catalog.aliases.count == 3)
}

@MainActor @Test func aliasesAreAddedEditedMovedAndDeleted() async throws {
    let (engine, _, _) = await makeEngine()
    let milk = try await engine.createItem(named: "Milk")
    let cream = try await engine.createItem(named: "Cream")
    try await engine.addAlias("moo juice", to: milk)
    await #expect(throws: ItemError.phraseTaken(by: "Milk")) { try await engine.addAlias("Moo Juice", to: cream) }
    await #expect(throws: ItemError.emptyPhrase) { try await engine.addAlias(" ?! ", to: cream) }
    let alias = try #require(await engine.itemCatalog().aliases(of: milk).first { $0.phrase == "moo juice" })
    await #expect(throws: ItemError.phraseTaken(by: "Cream")) { try await engine.editAlias(alias.id, phrase: "creams") }
    try await engine.editAlias(alias.id, phrase: "Cow Juice")
    #expect(await engine.itemCatalog().match("cow juice")?.id == milk)
    await engine.moveAlias(alias.id, to: cream)
    #expect(await engine.itemCatalog().match("cow juice")?.id == cream)
    await engine.deleteAlias(alias.id)
    #expect(await engine.itemCatalog().match("cow juice") == nil)
}

@MainActor @Test func renameKeepsTheOldPhraseAndUsuallyHaveIsSet() async throws {
    let (engine, _, _) = await makeEngine()
    let id = try await engine.createItem(named: "Sat")
    try await engine.renameItem(id, to: "Salt")
    await engine.setUsuallyHave(true, item: id)
    let catalog = await engine.itemCatalog()
    #expect(catalog.items.first?.name == "Salt")
    #expect(catalog.items.first?.usuallyHave == true)
    #expect(catalog.match("salt")?.id == id && catalog.match("sat")?.id == id)
}

@MainActor @Test func renamingToAnotherItemsPhraseIsRefused() async throws {
    let (engine, _, _) = await makeEngine()
    let milk = try await engine.createItem(named: "Milk")
    _ = try await engine.createItem(named: "Cream")
    await #expect(throws: ItemError.phraseTaken(by: "Cream")) { try await engine.renameItem(milk, to: "cream") }
}

@MainActor @Test func aPhraseLeftOnADeletedItemIsReclaimedNotDuplicated() async throws {
    let (engine, _, _) = await makeEngine()
    let gone = try await engine.createItem(named: "Gone")
    await engine.softDelete(.items, id: gone)
    #expect(await engine.itemCatalog().match("gone") == nil)
    let milk = try await engine.createItem(named: "Milk", phrase: "gone")
    let catalog = await engine.itemCatalog()
    #expect(catalog.match("gone")?.id == milk)
    #expect(catalog.aliases.filter { $0.phrase == "gone" }.count == 1)
}

@Test func suggestionsPutItemsSharingAWordFirst() {
    let catalog = ItemCatalog(
        items: [Item(id: UUID(), name: "Apples", usuallyHave: false), Item(id: UUID(), name: "Oat Milk", usuallyHave: false)],
        aliases: [])
    #expect(catalog.suggestions(for: "whole milk", matching: "").map(\.name) == ["Oat Milk", "Apples"])
    #expect(catalog.suggestions(for: "whole milk", matching: "app").map(\.name) == ["Apples"])
}

@MainActor @Test func mergeAndDeleteGoThroughTheServer() async throws {
    let (engine, _, remote) = await makeEngine()
    try await engine.mergeItem(UUID(), into: UUID())
    try await engine.deleteItem(UUID())
    #expect(await remote.log.filter { $0.hasPrefix("rpc") } == ["rpc merge_items", "rpc delete_item"])
}
