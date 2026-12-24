import Observation

nonisolated enum AddEntry: Identifiable, Hashable, Sendable {
    case search
    case work(String)

    var id: String {
        switch self {
        case .search: "search"
        case .work(let workID): "work:\(workID)"
        }
    }
}

@Observable
final class AddPresenter {
    var entry: AddEntry?
    private(set) var savedCount = 0
    var isShowingSaved = false

    func present(_ entry: AddEntry) {
        if self.entry == nil {
            self.entry = entry
        }
    }

    func close() {
        entry = nil
    }

    func closeAfterSaving() {
        savedCount += 1
        isShowingSaved = true
        close()
    }
}
