extension Array where Element: Hashable {
    /// The elements in order, each only the first time.
    func withoutRepeats() -> Self {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}
