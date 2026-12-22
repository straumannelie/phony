import Foundation
import Testing

@testable import Phony

struct SearchQueryTests {
    static let prefixes = ["k": ["k"], "kv": ["k"], "kk": ["k", "kk"], "op": ["op"], "opus": ["op"], "bwv": ["bwv"]]
    static let stopWords: Set<String> = ["the", "of", "fur", "de"]

    @Test(arguments: [
        ("Straße", "strasse"), ("Dvořák", "dvorak"), ("K.466", "k 466"), ("Boléro", "bolero"), ("n° 5", "n 5"),
        ("ﬁn_x", "fin_x"), ("Op. 64a", "op 64a"), ("  ", ""),
    ])
    func foldsLikeThePipeline(text: String, expected: String) {
        #expect(SearchQuery.fold(text) == expected)
    }

    @Test func squashRemovesEverySeparator() {
        #expect(SearchQuery.squash("K. 466") == "k466")
        #expect(SearchQuery.squash("Op. 64a") == "op64a")
    }

    @Test(arguments: [
        ("mozart k466", #""mozart" AND ("k466" OR "k 466")"#),
        ("kv 466", #"("k466" OR "kv 466")"#),
        ("k. 466", #"("k466" OR "k 466")"#),
        ("K466", #"("k466" OR "k 466")"#),
        ("KK 466", #"("k466" OR "kk466" OR "kk 466")"#),
        ("op.64a", #"("op64a" OR "op 64a")"#),
        ("dvorak", #""dvorak"*"#),
        ("Sonate für Klavier", #""sonate" AND "klavier"*"#),
        ("the art of fugue", #""art" AND "fugue"*"#),
        ("symphonie n° 5", #""symphonie" AND "n" AND "5"*"#),
        ("a", #""a"*"#),
    ])
    func buildsTheReferenceExpression(text: String, expected: String) {
        let terms = SearchQuery.terms(text, prefixes: Self.prefixes, stopWords: Self.stopWords)
        #expect(SearchQuery.expression(terms) == expected)
    }

    @Test func aBareNumberAlsoAsksForAWorkNumberedOrOpusExactlyThat() {
        let terms = SearchQuery.terms("Beethoven 5", prefixes: Self.prefixes, stopWords: Self.stopWords)
        #expect(SearchQuery.expression(terms) == #""beethoven" AND "5"*"#)
        #expect(
            SearchQuery.workOrder(terms).ranking == [
                #""beethoven" AND {title} : ("no 5" OR "op 5")"#, #""beethoven" AND {title} : ("no 5")"#,
            ])
        let reversed = SearchQuery.terms("9 dvor", prefixes: Self.prefixes, stopWords: Self.stopWords)
        #expect(
            SearchQuery.numberExpression(reversed, labels: SearchQuery.numberLabels)
                == #"{title} : ("no 9" OR "op 9") AND "dvor"*"#)
    }

    @Test(arguments: ["chopin op 28", "beethoven", "k525", "beethoven 5a"])
    func aQueryWithoutBareNumberKeepsThePlainOrder(text: String) {
        let terms = SearchQuery.terms(text, prefixes: Self.prefixes, stopWords: Self.stopWords)
        #expect(SearchQuery.workOrder(terms).order == SearchQuery.plainWorkOrder)
        #expect(SearchQuery.workOrder(terms).ranking.isEmpty)
    }

    @Test func aQueryOfStopWordsHasNoTerm() {
        #expect(SearchQuery.terms("the  of", prefixes: Self.prefixes, stopWords: Self.stopWords).isEmpty)
    }

    @Test func aPrefixWithoutNumberStaysAWord() {
        let terms = SearchQuery.terms("op posth", prefixes: Self.prefixes, stopWords: Self.stopWords)
        #expect(
            terms == [
                SearchTerm(alternatives: ["op"], isExact: false), SearchTerm(alternatives: ["posth"], isExact: false),
            ])
    }

    @Test func anUnknownGluedPrefixIsNotSplit() {
        let terms = SearchQuery.terms("xyz12", prefixes: Self.prefixes, stopWords: Self.stopWords)
        #expect(terms == [SearchTerm(alternatives: ["xyz12"], isExact: false)])
    }
}
