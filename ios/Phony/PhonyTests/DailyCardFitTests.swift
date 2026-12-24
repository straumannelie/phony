import CoreFoundation
import Testing

@testable import Phony

struct DailyCardFitTests {
    @Test func thePaintingTakesTheRoomLeftByAShortTitle() {
        #expect(DailyCardFit(naturalPainting: 226, available: 400, title: 50).painting == 226)
        #expect(DailyCardFit(naturalPainting: 226, available: 250, title: 50).painting == 200)
    }

    @Test func theTitleShrinksBeforeThePaintingLosesItsReadableHeight() {
        let fit = DailyCardFit(naturalPainting: 226, available: 250, title: 198)
        #expect(fit.maximumTitle == 130)
        #expect(fit.painting == 120)
        #expect(DailyCardFit(naturalPainting: 226, available: 60, title: 90).painting == 120)
        #expect(DailyCardFit(naturalPainting: 226, available: 60, title: 90).maximumTitle == 44)
    }

    @Test func withDiscoveriesTheTitleKeepsItsSize() {
        let fit = DailyCardFit(naturalPainting: 226)
        #expect(fit.maximumTitle == nil)
        #expect(fit.painting == 226)
    }
}
