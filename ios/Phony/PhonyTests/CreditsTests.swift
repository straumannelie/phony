import Foundation
import SwiftUI
import Testing
import UIKit

@testable import Phony

struct CreditsTests {
    @Test func everySourceNamesItsLicenseAndLinksToIt() {
        #expect(Credits.data.map(\.name) == ["Open Opus", "MusicBrainz", "Wikidata", "Wikipedia"])
        for credit in Credits.data + [Credits.paintings] {
            #expect(credit.source?.scheme == "https", "\(credit.name)")
            #expect(credit.licenseURL?.host() == "creativecommons.org", "\(credit.name)")
        }
    }

    @Test func theWikipediaLicenseIsTheOneOfTheBiographies() throws {
        let wikipedia = try #require(Credits.data.first { $0.name == "Wikipedia" })
        let licenses = try Catalogue.bundled().composers().compactMap(\.biography?.license)
        #expect(Set(licenses) == [wikipedia.license])
    }

    @Test(arguments: Credits.fonts)
    func everyFontCarriesItsLicenseText(font: FontCredit) throws {
        let text = try #require(Credits.licenseText(of: font.name))
        #expect(text.contains("SIL OPEN FONT LICENSE Version 1.1"))
        #expect(text.hasPrefix("Copyright"))
        #expect(text.contains(font.name.split(separator: " ")[0]))
    }

    @Test func theAppFontsAreAllCredited() {
        let families = Set(TextStyle.allCases.compactMap { UIFont(name: $0.postScriptName, size: 12)?.familyName })
        #expect(families.isSubset(of: Set(Credits.fonts.map(\.name))))
    }

    @Test func reflowingALicenseKeepsEveryWord() throws {
        for font in Credits.fonts {
            let url = try #require(Bundle.main.url(forResource: font.resource, withExtension: "txt"))
            let words = try String(contentsOf: url, encoding: .utf8).split(whereSeparator: \.isWhitespace)
                .filter { $0.count < 10 || !$0.allSatisfy { $0 == "-" } }
            #expect(Credits.licenseText(of: font.name)?.split(whereSeparator: \.isWhitespace) == words)
        }
    }

    @Test @MainActor func theLaunchScreenBandEndsWhereTheMastheadDoes() throws {
        let name = try #require(Bundle.main.object(forInfoDictionaryKey: "UILaunchStoryboardName") as? String)
        let launch = try #require(UIStoryboard(name: name, bundle: .main).instantiateInitialViewController())
        let band = try #require(launch.view.subviews.first)
        let bottom = try #require(
            launch.view.constraints.first { $0.firstItem === band && $0.firstAttribute == .bottom })
        #expect(bottom.constant == Layout.mastheadHeight)
        #expect(
            band.backgroundColor.map(Color.init(uiColor:))?.resolve(in: .init()) == Palette.blue.resolve(in: .init()))
        #expect(
            launch.view.backgroundColor.map(Color.init(uiColor:))?.resolve(in: .init())
                == Palette.paper.resolve(in: .init()))
    }
}
