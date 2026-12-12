import Testing
@testable import KitchenMateKit

@Test func tabsAppearInShellOrder() {
    #expect(AppTab.allCases.map(\.title) == ["Recipes", "Plan", "Groceries", "Settings"])
}

@Test func everyTabHasASymbol() {
    #expect(AppTab.allCases.allSatisfy { !$0.systemImage.isEmpty })
}

@Test func sharedIdentifiersMatchEntitlements() {
    #expect(SharedIdentifiers.appGroup == "group.com.roehaus.kitchenmate")
    #expect(SharedIdentifiers.keychainAccessGroupSuffix == "com.roehaus.kitchenmate.shared")
}
