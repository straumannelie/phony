#if DEBUG
    import Foundation
    import SwiftData

    enum SampleCollection {
        static let argument = "-phony-sample-collection"
        static let wideArgument = "-phony-sample-wide-collection"

        private struct Discovery {
            let workID: String
            var day: String?
            var rating: Rating?
            var note: String?
            var heardLive = false
        }

        private static let discoveries = [
            Discovery(workID: "9688"),
            Discovery(workID: "10074", rating: .lovedIt),
            Discovery(workID: "7809", rating: .enjoyedIt),
            Discovery(workID: "16373"),
            Discovery(workID: "16167", day: "2025-06-15"),
            Discovery(workID: "4552", day: "2026-10-01"),
            Discovery(
                workID: "2797", day: "2026-10-04", rating: .masterpiece,
                note: "When the second orchestra answers, the room suddenly feels twice as large."),
            Discovery(workID: "16259", day: "2026-10-08"),
            Discovery(
                workID: "27009", day: "2026-10-30", note: "That last chord. Everyone around me started laughing.",
                heardLive: true),
            Discovery(workID: "16143", rating: .masterpiece),
            Discovery(workID: "9231", day: "2026-12-06", rating: .masterpiece),
            Discovery(
                workID: "24527", day: "2026-12-12", rating: .masterpiece, note: "I’d love to play that opening again.",
                heardLive: true),
            Discovery(
                workID: "5112", day: "2026-12-12", note: "I could still feel the last three beats on the walk home.",
                heardLive: true),
            Discovery(workID: "16300", day: "2026-12-14"),
            Discovery(workID: "13331", day: "2026-12-21"),
        ]
        private static let toListen = ["4544", "22259", "7562", "5058", "19469", "22221"]

        private static let wideComposers = [
            ("Bach", 18), ("Beethoven", 15), ("Dvořák", 9), ("Brahms", 7), ("Elgar", 6), ("Mozart", 6), ("Vivaldi", 5),
            ("Chopin", 5), ("Ravel", 4), ("Debussy", 3), ("Monteverdi", 2), ("Shostakovich", 4), ("Britten", 1),
        ]
        private static let wideRatings: [Rating?] = [
            .enjoyedIt, nil, .lovedIt, .masterpiece, .enjoyedIt, .lovedIt, .notForMe, .enjoyedIt, .lovedIt, .lovedIt,
        ]

        static func fillWidely(_ context: ModelContext, catalogue: Catalogue) throws {
            let store = PersonalStore(context: context)
            let composers = try catalogue.composers()
            let works = try wideComposers.flatMap { name, count in
                try composers.first { $0.name == name }
                    .map { try catalogue.works(composerID: $0.id).prefix(count) } ?? []
            }
            for (index, work) in works.enumerated() {
                let day = Calendar.current.date(byAdding: .day, value: -(index * index * 7) % 400, to: .now)
                try store.saveDiscovery(
                    workID: work.id,
                    details: DiscoveryDetails(
                        day: index.isMultiple(of: 14)
                            ? nil : day.map { LocalDay(date: $0, timeZone: .current) },
                        rating: wideRatings[index % wideRatings.count], heardLive: index.isMultiple(of: 5)))
            }
            try store.setGivenName("Elie")
        }

        static func fill(_ context: ModelContext, givenName: String? = "Elie") throws {
            var moment = Date(timeIntervalSince1970: 1_797_000_000)
            let store = PersonalStore(context: context) {
                moment += 60
                return moment
            }
            for discovery in discoveries {
                try store.saveDiscovery(
                    workID: discovery.workID,
                    details: DiscoveryDetails(
                        day: discovery.day.flatMap(LocalDay.init(iso:)), rating: discovery.rating,
                        note: discovery.note, heardLive: discovery.heardLive))
            }
            for workID in toListen {
                try store.setToListen(true, workID: workID)
            }
            try store.setTopComposers(["198", "87", "145", "189"])
            try store.setGivenName(givenName)
        }
    }
#endif
