import Foundation

/// The planttext.com address that draws a PlantUML diagram. It holds the whole diagram, so a big one
/// makes an address that servers refuse, and planttext.com is never asked for one of those.
public enum PlantTextURL {
    /// The longest address made, in characters, each of them one byte. RFC 9110 recommends that
    /// everything on the web support addresses of at least 8,000 bytes, and servers' own defaults are
    /// about there: 8,190 for Apache's request line and 8 KB for nginx's. What planttext.com itself
    /// takes isn't documented, so nothing longer is known to work.
    public static let maximumLength = 8_000

    /// A diagram makes an address longer than `maximumLength`.
    public struct TooLong: Error, Equatable {
        /// The characters that the address would have.
        public let length: Int
    }

    /// The address that shows `script` as `format`: a picture, or planttext.com's editor for
    /// `.default`. `nil` when `script` isn't PlantUML.
    /// - Throws: `TooLong` when the diagram is too big for one.
    public static func url(
        for script: any DiagramOutputting, as format: BrowserPresentationFormat
    ) throws(TooLong) -> URL? {
        guard script.format == .plantuml else { return nil }
        let page = switch format {
        case .png: "api/plantuml/png/"
        case .svg: "api/plantuml/svg/"
        case .default: "?text="
        }
        let address = "https://www.planttext.com/\(page)\(script.encodeText())"
        let length = address.utf8.count
        guard length <= maximumLength else { throw TooLong(length: length) }
        return URL(string: address)
    }
}
