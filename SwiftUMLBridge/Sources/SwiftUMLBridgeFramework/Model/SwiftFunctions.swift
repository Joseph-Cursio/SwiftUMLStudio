/// Functions outside any type that come with Swift and Apple's frameworks, so no source declares them.
///
/// Only common ones are here. Any other is taken for a method, or for a type if it has a capital first.
enum SwiftFunctions {
    private static let names: Set<String> = [
        "assert", "assertionFailure", "autoreleasepool", "debugPrint", "dump", "fatalError",
        "isKnownUniquelyReferenced", "numericCast", "precondition", "preconditionFailure", "print", "readLine",
        "repeatElement", "stride", "type", "unsafeBitCast", "unsafeDowncast", "withAnimation",
        "withCheckedContinuation", "withCheckedThrowingContinuation", "withDiscardingTaskGroup", "withExtendedLifetime",
        "withObservationTracking", "withTaskCancellationHandler", "withTaskGroup", "withThrowingDiscardingTaskGroup",
        "withThrowingTaskGroup", "withTransaction", "withUnsafeContinuation", "withUnsafeCurrentTask",
        "withUnsafeMutablePointer", "withUnsafePointer", "withUnsafeTemporaryAllocation",
        "withUnsafeThrowingContinuation", "withoutActuallyEscaping", "NSClassFromString", "NSLocalizedString", "NSLog",
        "NSSelectorFromString", "NSStringFromClass", "NSStringFromSelector", "XCTExpectFailure", "XCTFail", "XCTSkipIf",
        "XCTSkipUnless", "XCTUnwrap",
    ]

    /// How many arguments without a label each of these has first. With fewer, it is a method: `min()` and
    /// `round()` are those of an array and a number.
    private static let unlabelled = [
        "abs": 1, "ceil": 1, "exit": 1, "floor": 1, "max": 2, "min": 2, "pow": 2, "round": 1, "sleep": 1, "sqrt": 1,
        "swap": 2, "usleep": 1, "zip": 2,
    ]

    /// Types that have a method of the same name that takes as many: `round(.up)` and `zip(one, two)`. In an
    /// extension of one, the name is the method's.
    private static let methods: [String: Set<String>] = [
        "round": ["BinaryFloatingPoint", "CGFloat", "Double", "Float", "Float16", "Float80", "FloatingPoint"],
        "zip": ["AnyPublisher", "CurrentValueSubject", "Future", "Just", "PassthroughSubject", "Publisher"],
    ]

    /// Whether a call to `name` in code of `type` is to such a function.
    static func contains(_ name: String, passed arguments: CallArguments?, in type: String?) -> Bool {
        if let type, methods[name]?.contains(type) == true { return false }
        let labels = arguments?.labels ?? []
        if let count = unlabelled[name] { return labels.prefix { $0 == "_" }.count >= count }
        // `data.withUnsafeBytes { }` is the data's own.
        if name == "withUnsafeBytes" || name == "withUnsafeMutableBytes" { return labels.first == "of" }
        return names.contains(name) || name.hasPrefix("XCTAssert")
    }
}
