extension Collection {
    nonisolated var nilIfEmpty: Self? {
        isEmpty ? nil : self
    }
}
