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
                #""beethoven" AND {title} : ("no 5" OR "op 5")"#, #""beethoven" OR "5""#, #""beethoven" AND "5""#,
                #""beethoven" AND {title} : ("no 5")"#,
            ])
        let reversed = SearchQuery.terms("9 dvor", prefixes: Self.prefixes, stopWords: Self.stopWords)
        #expect(
            SearchQuery.numberExpression(reversed, labels: SearchQuery.numberLabels)
                == #"{title} : ("no 9" OR "op 9") AND "dvor"*"#)
    }

    @Test(arguments: ["chopin op 28", "beethoven", "k525", "beethoven 5a"])
    func aQueryWithoutBareNumberKeepsThePlainOrder(text: String) {
        let terms = SearchQuery.terms(text, prefixes: Self.prefixes, stopWords: Self.stopWords)
        #expect(!SearchQuery.workOrder(terms).order.contains(SearchQuery.symphony))
        #expect(SearchQuery.workOrder(terms).ranking.count == 2)
    }

    @Test func worksRankByTheirComposerThenWholeWords() {
        let sacre = SearchQuery.terms("Le Sacre", prefixes: Self.prefixes, stopWords: ["le"])
        #expect(SearchQuery.expression(sacre) == #""sacre"*"#)
        #expect(SearchQuery.wholeWordsExpression(sacre) == #""sacre""#)
        let mendelssohn = SearchQuery.terms("op 64 mendelssohn", prefixes: Self.prefixes, stopWords: Self.stopWords)
        #expect(SearchQuery.composerNamesExpression(mendelssohn) == #""op64" OR "op 64" OR "mendelssohn""#)
        #expect(SearchQuery.workOrder(mendelssohn).order.hasPrefix("found.partial, w.composer_id IN"))
    }

    @Test func theComposerFallbackAllowsAFewEditsByWordLength() {
        #expect(SearchQuery.editDistance("tchaikowsky", "tchaikovsky") == 1)
        #expect(SearchQuery.editDistance("tchaikowsky", "tschaikowsky") == 1)
        #expect(SearchQuery.editDistance("", "bach") == 4)
        #expect(["bah", "mozzart", "tchaikowsky"].map(SearchQuery.allowedEdits) == [0, 1, 2])
        let tchaikovsky = ComposerForms(
            id: "79",
            forms: SearchQuery.composerForms(["Tchaikovsky", "Pyotr Ilyich Tchaikovsky", "Tschaikowsky\nPeter"]),
            priority: 1, num: 79)
        let bach = ComposerForms(
            id: "87", forms: SearchQuery.composerForms(["Bach", "Johann Sebastian Bach", nil]), priority: 1, num: 87)
        #expect(SearchQuery.closestComposers(words: ["tchaikowsky"], candidates: [bach, tchaikovsky]) == ["79"])
        #expect(SearchQuery.closestComposers(words: ["mozart", "tchaikowsky"], candidates: [tchaikovsky]).isEmpty)
        #expect(SearchQuery.closestComposers(words: ["piotr", "tchaikowsky"], candidates: [tchaikovsky]) == ["79"])
        #expect(SearchQuery.closestComposers(words: ["bahc"], candidates: [bach]).isEmpty)
        #expect(SearchQuery.closestComposers(words: [], candidates: [bach]).isEmpty)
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
