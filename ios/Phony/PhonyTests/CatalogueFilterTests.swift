import Foundation
import Testing

@testable import Phony

struct CatalogueFilterTests {
    static let catalogue = try! Catalogue.bundled()

    static func filter(_ pairs: [(FilterFamily, String)], query: String = "") -> CatalogueFilter {
        var filter = CatalogueFilter(query: query)
        for (family, value) in pairs {
            filter.toggle(value, in: family)
        }
        return filter
    }

    @Test func allCelloConcertosAreFound() throws {
        let filter = Self.filter([(.form, "Concerto"), (.instrument, "Cello")])
        let works = try Self.catalogue.catalogueWorks(filter)
        #expect(works.count == 160)
        #expect(Set(["24527", "22248", "22300", "15105"]).isSubset(of: Set(works.map(\.id))))
        #expect(CatalogueTitle.natural(filter) == "Cello Concertos")
        let groups = CatalogueResults.byComposer(works, isRanked: false)
        let dvorak = try #require(groups.first { $0.composerID == "22248" || $0.works.contains { $0.id == "22248" } })
        #expect(dvorak.composerName == "Antonín Dvořák")
        let names = groups.map(\.composerName)
        #expect(names.firstIndex(of: "Antonín Dvořák")! < names.firstIndex(of: "Edward Elgar")!)
    }

    @Test func aConcertoWithoutKnownSoloistsMatchesItsListedInstruments() throws {
        let concertos = try Self.catalogue.catalogueWorks(Self.filter([(.form, "Concerto"), (.instrument, "Cello")]))
        #expect(concertos.count == 160)
        #expect(Set(["22374", "17290", "12155", "24527"]).isSubset(of: Set(concertos.map(\.id))))
    }

    @Test func concertosMatchTheirSoloistsOnlyWhenTheFormIsChosen() throws {
        let albinoniForSoloViolin = "2121"
        let concertos = try Self.catalogue.catalogueWorks(Self.filter([(.form, "Concerto"), (.instrument, "Cello")]))
        #expect(!concertos.contains { $0.id == albinoniForSoloViolin })
        let anyForm = try Self.catalogue.catalogueWorks(Self.filter([(.instrument, "Cello")]))
        #expect(anyForm.count == 1516)
        #expect(anyForm.contains { $0.id == albinoniForSoloViolin })
        let sonatas = try Self.catalogue.catalogueWorks(Self.filter([(.form, "Sonata"), (.instrument, "Cello")]))
        let both = try Self.catalogue.catalogueWorks(
            Self.filter([(.form, "Concerto"), (.form, "Sonata"), (.instrument, "Cello")]))
        #expect(sonatas.contains { $0.id == "16167" })
        #expect(Set(both.map(\.id)) == Set(concertos.map(\.id)).union(sonatas.map(\.id)))
    }

    @Test func theUndiscoveredRomanticSymphoniesLeaveTheDiscoveredOnesOut() throws {
        let filter = Self.filter([(.form, "Symphony"), (.era, "Romantic")])
        let works = try Self.catalogue.catalogueWorks(filter)
        #expect(works.count == 113)
        #expect(CatalogueTitle.natural(filter) == "Romantic Symphonies")
        let undiscovered = CatalogueResults.filter(works, status: .undiscovered, discovered: ["7706", "7638"])
        #expect(undiscovered.count == 111)
        #expect(!undiscovered.contains { $0.id == "7706" })
        let discovered = CatalogueResults.filter(works, status: .discovered, discovered: ["7706", "7638", "24527"])
        #expect(discovered.map(\.id).sorted() == ["7638", "7706"])
    }

    @Test func valuesOfOneFamilyAreUnitedAndFamiliesIntersected() throws {
        let union = try Self.catalogue.catalogueWorks(Self.filter([(.form, "Concerto"), (.form, "Sonata")]))
        #expect(union.count == 1482 + 1856)
        let both = try Self.catalogue.catalogueWorks(
            Self.filter([(.form, "Concerto"), (.form, "Sonata"), (.composer, "198")]))
        #expect(both.allSatisfy { $0.composerID == "198" })
        #expect(both.contains { $0.id == "24527" })
        #expect(try Self.catalogue.catalogueWorks(CatalogueFilter()).count == 25150)
    }

    @Test func aQueryNarrowsTheFiltersAndKeepsTheSearchRanking() throws {
        let works = try Self.catalogue.catalogueWorks(Self.filter([(.form, "Concerto")], query: "elgar cello"))
        #expect(works.first?.id == "24527")
        #expect(works.allSatisfy { $0.composerID == "198" || $0.title.localizedCaseInsensitiveContains("cello") })
        #expect(try Self.catalogue.catalogueWorks(CatalogueFilter(query: "the")).isEmpty)
        let groups = CatalogueResults.byComposer(works, isRanked: true)
        #expect(groups.first?.composerID == "198")
    }

    @Test func toggledValuesClearAndCountActiveFamilies() {
        var filter = Self.filter([(.form, "Concerto"), (.instrument, "Cello")])
        #expect(filter.activeFamilies == [.form, .instrument])
        filter.toggle("Concerto", in: .form)
        #expect(filter.activeFamilies == [.instrument])
        filter.clear(.instrument)
        #expect(filter.isEmpty)
    }

    @Test func theOptionsComeFromTheCatalogue() throws {
        let forms = try Self.catalogue.filterOptions(.form)
        #expect(forms.count == 91)
        #expect(forms.first { $0.value == "Concerto" }?.count == 1482)
        let instruments = try Self.catalogue.filterOptions(.instrument)
        #expect(instruments.count == 44)
        #expect(instruments.first { $0.value == "Cello" }?.count == 1516)
        let eras = try Self.catalogue.filterOptions(.era)
        #expect(eras.first?.value == "Medieval")
        #expect(
            try Self.catalogue.filterOptions(.genre).map(\.value) == [
                "Chamber", "Keyboard", "Orchestral", "Stage", "Vocal",
            ])
        let composers = try Self.catalogue.filterOptions(.composer)
        #expect(composers.count == 220)
        #expect(composers.first { $0.value == "198" }?.label == "Edward Elgar")
    }

    @Test func wideCombinationsAnswerQuickly() throws {
        let wide = Self.filter([
            (.instrument, "Piano"), (.instrument, "Violin"), (.instrument, "Cello"), (.era, "Romantic"),
            (.era, "Late Romantic"), (.era, "Early Romantic"), (.genre, "Chamber"), (.genre, "Keyboard"),
        ])
        let clock = ContinuousClock()
        var count = 0
        let filtered = try clock.measure { count = try Self.catalogue.catalogueWorks(wide).count }
        var all: [WorkSummary] = []
        let everything = try clock.measure { all = try Self.catalogue.catalogueWorks(CatalogueFilter()) }
        let total = all.count
        var groups = 0
        let grouped = clock.measure { groups = CatalogueResults.byComposer(all, isRanked: false).count }
        let titled = clock.measure { _ = CatalogueResults.byTitle(all) }
        let searched = try clock.measure {
            _ = try Self.catalogue.catalogueWorks(Self.filter([(.genre, "Orchestral")], query: "concerto"))
        }
        print(
            "catalogue timing: wide \(count) works in \(filtered), all \(total) works in \(everything), query in \(searched), \(groups) groups in \(grouped), by title in \(titled)"
        )
        #expect(count > 0)
        #expect(filtered < .seconds(1))
    }
}

struct CatalogueTitleTests {
    @Test(arguments: [
        ("Concerto", "Concertos"), ("Symphony", "Symphonies"), ("Mass", "Masses"), ("March", "Marches"),
        ("Rhapsody", "Rhapsodies"), ("Concerto grosso", "Concerti grossi"), ("Trio sonata", "Trio sonatas"),
        ("Prelude and fugue", "Preludes and fugues"),
    ])
    func formsArePluralised(form: String, plural: String) {
        #expect(CatalogueTitle.plural(form) == plural)
    }

    @Test func uncountableFormsFallBackToCatalogue() {
        var filter = CatalogueFilter()
        filter.toggle("Incidental music", in: .form)
        #expect(CatalogueTitle.natural(filter) == nil)
    }

    @Test func theNaturalTitleNeedsOneFormAndAtMostOneInstrumentAndEra() {
        var filter = CatalogueFilter()
        filter.toggle("Sonata", in: .form)
        filter.toggle("Viola da gamba", in: .instrument)
        filter.toggle("Baroque", in: .era)
        #expect(CatalogueTitle.natural(filter) == "Baroque Viola da Gamba Sonatas")
        filter.toggle("Cello", in: .instrument)
        #expect(CatalogueTitle.natural(filter) == nil)
        var other = CatalogueFilter()
        other.toggle("Symphony", in: .form)
        other.toggle("198", in: .composer)
        #expect(CatalogueTitle.natural(other) == nil)
        #expect(CatalogueTitle.natural(CatalogueFilter()) == nil)
    }

    @Test func theCriteriaListTheQueryAndTheValues() {
        var filter = CatalogueFilter(query: " cello ")
        filter.toggle("Sonata", in: .form)
        filter.toggle("Concerto", in: .form)
        filter.toggle("198", in: .composer)
        #expect(
            CatalogueTitle.criteria(filter, composerNames: ["198": "Elgar"]) == [
                "“cello”", "Concerto, Sonata", "Elgar",
            ])
    }

    @Test func theExamplesAreTheThreeMostFrequentValues() throws {
        let catalogue = try Catalogue.bundled()
        let forms = try catalogue.filterOptions(.form)
        #expect(CatalogueTitle.examples(forms, family: .form, composerNames: [:]) == "Concerto, Sonata, Song")
        let composers = try catalogue.filterOptions(.composer)
        let names = Dictionary(uniqueKeysWithValues: try catalogue.composers().map { ($0.id, $0.name) })
        #expect(CatalogueTitle.examples(composers, family: .composer, composerNames: names) == "Bach, Haydn, Schubert")
    }
}
