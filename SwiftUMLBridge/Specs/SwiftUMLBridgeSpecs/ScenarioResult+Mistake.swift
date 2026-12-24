import Gherkin

extension ScenarioResult {
    /// The step that stopped the scenario before it checked anything, because the scenario itself is
    /// wrong: one that no definition matches, or more than one, or a `Given` that failed.
    ///
    /// A `@wip` scenario is expected to fail, but by what it says not being so yet. Stopped by a
    /// mistake, it would go on failing after the bug is fixed, and never say to take the tag off.
    var mistake: PickleStep? {
        guard let failure else { return nil }
        switch failure.status {
        case .undefined, .ambiguous: return failure.step
        case .failed: return failure.step.type == .context ? failure.step : nil
        case .passed, .skipped: return nil
        }
    }
}
