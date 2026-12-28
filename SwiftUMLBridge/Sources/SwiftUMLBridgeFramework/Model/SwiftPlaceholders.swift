/// The generic parameters and associated types of common types that come with Swift and Apple's frameworks, as an
/// extension of one can name them.
enum SwiftPlaceholders {
    private static let collection: Set<String> = ["Element", "Index", "Indices", "Iterator", "SubSequence"]

    private static let names: [String: Set<String>] = [
        "Array": ["Element"], "ArraySlice": ["Element"], "AsyncSequence": ["AsyncIterator", "Element", "Failure"],
        "AsyncStream": ["Element"], "AsyncThrowingStream": ["Element", "Failure"],
        "BidirectionalCollection": collection, "Binding": ["Value"], "ClosedRange": ["Bound"], "Collection": collection,
        "ContiguousArray": ["Element"], "Dictionary": ["Key", "Value"], "Identifiable": ["ID"],
        "IteratorProtocol": ["Element"], "KeyedDecodingContainer": ["Key"], "KeyedEncodingContainer": ["Key"],
        "LazySequenceProtocol": ["Element", "Elements", "Iterator"], "MutableCollection": collection,
        "Optional": ["Wrapped"], "Publisher": ["Failure", "Output"], "RandomAccessCollection": collection,
        "Range": ["Bound"], "RangeReplaceableCollection": collection, "RawRepresentable": ["RawValue"],
        "Result": ["Failure", "Success"], "Sequence": ["Element", "Iterator"], "Set": ["Element"],
        "Strideable": ["Stride"], "Task": ["Failure", "Success"], "UnsafeBufferPointer": ["Element"],
        "UnsafeMutableBufferPointer": ["Element"], "UnsafeMutablePointer": ["Pointee"], "UnsafePointer": ["Pointee"],
    ]

    static func contains(_ name: String, of type: String) -> Bool { names[type]?.contains(name) == true }
}
