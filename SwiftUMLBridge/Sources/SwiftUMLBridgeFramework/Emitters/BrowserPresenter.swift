import AppKit
import Foundation

/// Presentation formats supported to render PlantUML scripts in browser
public enum BrowserPresentationFormat: Sendable {
    case png
    case svg
    case `default`
}

/// Compress diagram into a URL and open in browser. A PlantUML diagram too big for one
/// (`PlantTextURL.maximumLength`) isn't opened, and planttext.com isn't contacted: an error is
/// logged. To handle that yourself, ask for its address first (`PlantTextURL.url(for:as:)`).
public struct BrowserPresenter: DiagramPresenting {
    public private(set) var format: BrowserPresentationFormat

    public init(format: BrowserPresentationFormat = .default) {
        self.format = format
    }

    public func present(script: any DiagramOutputting) async {
        let url: URL?
        switch script.format {
        case .plantuml:
            do {
                url = try PlantTextURL.url(for: script, as: format)
            } catch {
                BridgeLogger.shared.error(
                    "the diagram is too big for planttext.com: its address has \(error.length) characters, "
                        + "and at most \(PlantTextURL.maximumLength) are sent"
                )
                return
            }

        case .mermaid:
            url = mermaidLiveURL(for: script.text)

        case .nomnoml:
            url = nomnomlLiveURL(for: script.text)

        case .svg:
            // SVG is self-contained; write to temp file and open
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("diagram.svg")
            try? script.text.write(to: tempURL, atomically: true, encoding: .utf8)
            url = tempURL
        }
        guard let url else {
            BridgeLogger.shared.error("could not form a URL for the \(script.format) diagram")
            return
        }
        _ = await MainActor.run { NSWorkspace.shared.open(url) }
    }

    private func nomnomlLiveURL(for text: String) -> URL {
        let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "https://nomnoml.com/#view/\(encoded)")
            ?? URL(string: "https://nomnoml.com")!
    }

    private func mermaidLiveURL(for text: String) -> URL {
        let payload: [String: Any] = [
            "code": text,
            "mermaid": ["theme": "default"],
        ]
        let data = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
        let base64 = data.base64EncodedString()
        return URL(string: "https://mermaid.live/view#base64:\(base64)")
            ?? URL(string: "https://mermaid.live")!
    }
}
