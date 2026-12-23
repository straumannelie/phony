import Foundation

nonisolated struct DiscoveryDraft: Equatable, Sendable {
    var hasDate: Bool
    var date: Date
    var rating: Rating?
    var note: String
    var heardLive: Bool
    var favouriteMovements: [FavouriteMovement]

    init(values: WorkRecordValues?, now: Date, timeZone: TimeZone) {
        let discovery = values.flatMap { $0.isDiscovered ? $0 : nil }
        hasDate = discovery.map { $0.discoveryDay != nil } ?? true
        date = discovery?.discoveryDay?.date(in: timeZone) ?? now
        rating = discovery?.rating
        note = discovery?.note ?? ""
        heardLive = discovery?.heardLive ?? false
        favouriteMovements = values?.favouriteMovements ?? []
    }

    mutating func choose(_ rating: Rating) {
        self.rating = self.rating == rating ? nil : rating
    }

    mutating func removeDate() {
        hasDate = false
    }

    mutating func addDate(now: Date) {
        hasDate = true
        date = now
    }

    func isFavourite(_ movement: FavouriteMovement) -> Bool {
        favouriteMovements.contains { $0.identity == movement.identity }
    }

    mutating func toggleFavourite(_ movement: FavouriteMovement) {
        if isFavourite(movement) {
            favouriteMovements.removeAll { $0.identity == movement.identity }
        } else {
            favouriteMovements.append(movement)
        }
    }

    func details(in timeZone: TimeZone) -> DiscoveryDetails {
        DiscoveryDetails(
            day: hasDate ? LocalDay(date: date, timeZone: timeZone) : nil, rating: rating, note: note,
            heardLive: heardLive, favouriteMovements: favouriteMovements
        )
    }

    static func movements(of work: Work, values: WorkRecordValues?) -> [FavouriteMovement] {
        let listed = work.movements.map { FavouriteMovement(musicbrainzID: $0.musicbrainzID, title: $0.title) }
        return WorkRecordMerge.union(listed, values?.favouriteMovements ?? [])
    }
}
