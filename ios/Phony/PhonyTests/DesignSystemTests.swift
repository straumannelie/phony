import SwiftUI
import Testing
import UIKit

@testable import Phony

@MainActor
struct DesignSystemTests {
    @Test(arguments: TextStyle.allCases)
    func everyTextStyleUsesARegisteredFont(style: TextStyle) {
        #expect(UIFont(name: style.postScriptName, size: style.size) != nil)
    }

    @Test func theMarginFollowsTheScreenWidth() {
        #expect(Layout.margin(forWidth: 440) == 22.88)
        #expect(Layout.margin(forWidth: 393) == 0.052 * 393)
        #expect(Layout.margin(forWidth: 320) == 16.64)
        #expect(Layout.margin(forWidth: 280) == 16)
        #expect(Layout.margin(forWidth: 600) == 23)
    }

    @Test func everyMarkAndTabImageIsInTheAssetCatalogue() {
        let names = [
            "TabHome", "TabComposers", "TabAdd", "TabAddSanguine", "TabCatalogue", "TabLibrary", "MarkDiscovered",
            "MarkFavoriteComposer", "MarkFavoriteMovement", "MarkMasterpiece", "MarkSoundholeLeft",
            "MarkSoundholeRight", "MarkToListen", "MarkUnderline", "Wordmark",
        ]
        for name in names {
            #expect(UIImage(named: name) != nil, "\(name)")
        }
    }

    @Test(
        .enabled(if: ProcessInfo.processInfo.environment["PHONY_SNAPSHOT_DIR"] != nil),
        arguments: DesignGallery.allCases
    )
    func writesAPreviewCapture(section: DesignGallery) throws {
        let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["PHONY_SNAPSHOT_DIR"]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let renderer = ImageRenderer(
            content: section.view.frame(width: Layout.referenceWidth).background(Palette.paper)
        )
        renderer.scale = 2
        let image = try #require(renderer.uiImage)
        let data = try #require(image.pngData())
        try data.write(to: folder.appending(path: "1a-\(section.rawValue).png"))
    }
}
