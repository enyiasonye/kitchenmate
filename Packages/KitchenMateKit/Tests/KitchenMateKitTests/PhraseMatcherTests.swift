import Foundation
import Testing
@testable import KitchenMateKit

@Test(arguments: [
    ("  Whole Milk  ", "whole milk"),
    ("Eggo Waffles!", "eggo waffle"),
    ("half-and-half", "half and half"),
    ("Frank's RedHot", "frank redhot"),
    ("Frank’s   RedHot", "frank redhot"),
    ("salt,\tpepper", "salt pepper"),
    ("Cherry Tomatoes", "cherry tomato"),
    ("berries", "berry"),
    ("cookies", "cookie"),
    ("pies", "pie"),
    ("peaches", "peach"),
    ("radishes", "radish"),
    ("boxes", "box"),
    ("bay leaves", "bay leaf"),
    ("olives", "olive"),
    ("cheeses", "cheese"),
    ("hummus", "hummus"),
    ("asparagus", "asparagus"),
    ("swiss", "swiss"),
    ("gas", "gas"),
    ("chilies", "chili"),
    ("chilis", "chili"),
    ("kiwis", "kiwi"),
    ("ganaches", "ganache"),
    ("!!!", ""),
])
func normalisesPhrases(input: String, expected: String) {
    #expect(PhraseMatcher.normalize(input) == expected)
}

@Test(arguments: ["cookies", "molasses", "bay leaves", "Cherry Tomatoes", "quiches", "couscous"])
func normalisingTwiceChangesNothing(input: String) {
    let once = PhraseMatcher.normalize(input)
    #expect(PhraseMatcher.normalize(once) == once)
}

@Test func singularAndPluralMatchEachOther() {
    for (one, many) in [("cookie", "cookies"), ("quiche", "quiches"), ("tomato", "tomatoes"), ("glass", "glasses")] {
        #expect(PhraseMatcher.normalize(one) == PhraseMatcher.normalize(many))
    }
}
