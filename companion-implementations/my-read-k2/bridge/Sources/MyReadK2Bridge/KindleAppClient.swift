import AppKit
import ApplicationServices
import CryptoKit
import Foundation

enum PageDirection {
    case next
    case previous

    // Kindle interprets Page Down/Up as logical next/previous in both
    // left-to-right books and right-to-left (e.g. Japanese vertical) books.
    // Left/Right arrows are physical directions and reverse with the layout.
    // All navigation, including prefetch and restoration, goes through here.
    var keyCode: CGKeyCode { self == .next ? 121 : 116 }
}

struct KindlePage: Equatable, Sendable {
    let text: String
    let identifier: String
    let start: Int?
    let end: Int?
    /// Set on picture-only pages, whose text is the same "画像" on every page.
    var imageDigest: String? = nil

    var fingerprint: String {
        if let start, let end { return "kindle-position:\(start)-\(end)" }
        var source = identifier + "\n" + text
        if let imageDigest { source += "\n" + imageDigest }
        return Self.hex(SHA256.hash(data: Data(source.utf8)))
    }

    static func hex<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    static func positions(from identifier: String) -> (start: Int?, end: Int?) {
        guard identifier.hasPrefix("pageDetails:"),
              let data = String(identifier.dropFirst("pageDetails:".count)).data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return (nil, nil) }

        func short(_ key: String) -> Int? {
            (json[key] as? [String: Any])?["short"] as? Int
        }
        return (short("start"), short("end"))
    }
}

final class KindleAppClient {
    static let bundleIdentifier = "com.amazon.Lassen"

    private(set) var application: NSRunningApplication?
    private var appElement: AXUIElement?
    private var requestedScreenAccess = false

    func attach() throws -> [String: JSONValue] {
        guard let running = NSRunningApplication.runningApplications(
            withBundleIdentifier: Self.bundleIdentifier).first
        else {
            throw BridgeFailure(
                code: "NO_KINDLE_APP",
                message: "Kindle.app is not running. Open a book in Kindle first.")
        }
        guard AXIsProcessTrusted() else {
            throw BridgeFailure(
                code: "ACCESSIBILITY_PERMISSION_REQUIRED",
                message: "Emacs (or the launching terminal) needs macOS Accessibility permission to read Kindle.app.")
        }
        application = running
        appElement = AXUIElementCreateApplication(running.processIdentifier)
        _ = try capturePage()
        return [
            "targetId": .string(String(running.processIdentifier)),
            "title": .string(KindleBookCatalog.currentTitle() ?? "Kindle.app"),
            "url": .string("kindle-app://reader")
        ]
    }

    func capturePage() throws -> KindlePage {
        guard let appElement else {
            throw BridgeFailure(code: "TARGET_DISCONNECTED", message: "Attach to Kindle.app first.")
        }
        guard let pageElement = findPageElement(in: appElement, depth: 0) else {
            throw BridgeFailure(
                code: "NO_PAGE_TEXT",
                message: "No open Kindle page was found. Open a book and try again.")
        }
        let identifier = stringAttribute(kAXIdentifierAttribute, of: pageElement) ?? ""
        guard let rawText = stringAttribute(kAXValueAttribute, of: pageElement) else {
            throw BridgeFailure(code: "NO_PAGE_TEXT", message: "Kindle exposed no page text.")
        }
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw BridgeFailure(code: "NO_PAGE_TEXT", message: "The current Kindle page is empty.")
        }
        let positions = KindlePage.positions(from: identifier)
        var page = KindlePage(text: text, identifier: identifier,
                              start: positions.start, end: positions.end)
        // Without this, consecutive picture pages look like an unmoved page.
        // Without screen access the text alone identifies the page, as before.
        if ImagePlaceholder.isImageOnly(text), (try? closeToolbar()) != nil,
           let geometry = geometry(of: pageElement),
           let snapshot = try? PageSnapshot.capture(geometry) {
            let pixels = snapshot.pixelBytes(of: snapshot.pictureRects(geometry, text: text))
            page.imageDigest = KindlePage.hex(SHA256.hash(data: pixels))
        }
        return page
    }

    /// Cut the pictures of PAGE, which must be the displayed page.
    func pageImages(_ page: KindlePage) throws -> [PageImage] {
        try closeToolbar()
        guard let appElement,
              let pageElement = findPageElement(in: appElement, depth: 0),
              let geometry = geometry(of: pageElement)
        else {
            throw BridgeFailure(code: "IMAGE_CAPTURE_FAILED",
                                message: "The page position is not available.")
        }
        if !CGPreflightScreenCaptureAccess() && !requestedScreenAccess {
            // Lists Emacs in the system settings; macOS asks only once.
            requestedScreenAccess = true
            _ = CGRequestScreenCaptureAccess()
        }
        let snapshot = try PageSnapshot.stable(geometry)
        return snapshot.pictureRects(geometry, text: page.text)
            .compactMap(snapshot.picture)
    }

    private func geometry(of pageElement: AXUIElement) -> PageGeometry? {
        guard let application,
              let window = elementAttribute(kAXWindowAttribute, of: pageElement),
              let windowFrame = frame(of: window),
              let textArea = frame(of: pageElement)
        else { return nil }
        let chrome = elementsAttribute(kAXChildrenAttribute, of: window)
            .filter {
                let role = stringAttribute(kAXRoleAttribute, of: $0)
                return role == kAXButtonRole || role == kAXStaticTextRole
            }
            .compactMap(frame(of:)) + buttonFrames(in: window, depth: 0)
        return PageGeometry(processIdentifier: application.processIdentifier,
                            window: windowFrame, textArea: textArea, chrome: chrome)
    }

    /// Kindle draws its page-turn and bookmark buttons over the page.
    private func buttonFrames(in element: AXUIElement, depth: Int) -> [CGRect] {
        guard depth <= 10 else { return [] }
        return elementsAttribute(kAXChildrenAttribute, of: element).flatMap { child in
            stringAttribute(kAXRoleAttribute, of: child) == kAXButtonRole
                ? [frame(of: child)].compactMap { $0 }
                : buttonFrames(in: child, depth: depth + 1)
        }
    }

    /// Controls shown only while Kindle's toolbars cover the page.  Which of them
    /// exist depends on the book and on the reading aids in use.
    private static let toolbarIdentifiers: Set<String> = [
        "BookmarkButton", "PlayPause", "PageLocationText", "BluePage"
    ]

    /// Appears once the toolbars have finished closing.
    private static let fullPageIdentifiers: Set<String> = ["bookmark-full-page-view"]

    private func contains(_ identifiers: Set<String>, in element: AXUIElement,
                          depth: Int = 0) -> Bool {
        guard depth <= 10 else { return false }
        if let identifier = stringAttribute(kAXIdentifierAttribute, of: element),
           identifiers.contains(identifier) { return true }
        return elementsAttribute(kAXChildrenAttribute, of: element).contains {
            contains(identifiers, in: $0, depth: depth + 1)
        }
    }

    private func wait(seconds: TimeInterval, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            if Date() >= deadline { return false }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return true
    }

    /// Close the toolbars which a click or tap on the page opens.  Until they
    /// close, Kindle ignores page keys or applies them late.
    private func closeToolbar() throws {
        guard let application, let appElement,
              let window = elementAttribute(kAXMainWindowAttribute, of: appElement),
              contains(Self.toolbarIdentifiers, in: window)
        else { return }
        try post(53, to: application)  // Escape
        guard wait(seconds: 2, until: { !contains(Self.toolbarIdentifiers, in: window) }) else {
            throw BridgeFailure(code: "KINDLE_TOOLBAR_OPEN",
                                message: "Close the Kindle.app toolbar and try again.")
        }
        // Keys sent during the closing animation (about 0.3 s) are lost too.
        _ = wait(seconds: 0.8) { contains(Self.fullPageIdentifiers, in: window) }
        Thread.sleep(forTimeInterval: 0.1)
    }

    private func post(_ keyCode: CGKeyCode, to application: NSRunningApplication) throws {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else {
            throw BridgeFailure(code: "INPUT_FAILED", message: "Could not create a Kindle key event.")
        }
        down.postToPid(application.processIdentifier)
        Thread.sleep(forTimeInterval: 0.02)
        up.postToPid(application.processIdentifier)
    }

    func turn(_ direction: PageDirection, pollMilliseconds: Int,
              stableSamples: Int, timeoutMilliseconds: Int) throws -> KindlePage {
        guard let application else {
            throw BridgeFailure(code: "TARGET_DISCONNECTED", message: "Attach to Kindle.app first.")
        }
        try closeToolbar()
        let before = try capturePage()
        try post(direction.keyCode, to: application)

        let poll = max(pollMilliseconds, 25)
        let timeout = max(timeoutMilliseconds, poll)
        let requiredStableSamples = max(stableSamples, 1)
        var elapsed = 0
        var lastChangedPage: KindlePage?
        var stableCount = 0
        while elapsed <= timeout {
            Thread.sleep(forTimeInterval: Double(poll) / 1000.0)
            elapsed += poll
            guard let page = try? capturePage(), page.fingerprint != before.fingerprint else {
                continue
            }
            if page.fingerprint == lastChangedPage?.fingerprint {
                stableCount += 1
            } else {
                lastChangedPage = page
                stableCount = 1
            }
            if stableCount >= requiredStableSamples {
                return page
            }
        }
        throw BridgeFailure(
            code: "PAGE_DID_NOT_CHANGE",
            message: "Kindle.app did not change pages after the page-key event.")
    }

    private func findPageElement(in element: AXUIElement, depth: Int,
                                 insideReaderView: Bool = false) -> AXUIElement? {
        guard depth <= 10 else { return nil }
        let identifier = stringAttribute(kAXIdentifierAttribute, of: element) ?? ""
        if identifier.hasPrefix("pageDetails:") {
            return element
        }

        // Older Kindle releases exposed the page itself with a pageDetails:
        // identifier.  Current releases expose an unlabelled AXGenericElement
        // containing the text below a group identified as ReaderView.
        let isInsideReaderView = insideReaderView || identifier == "ReaderView"
        if isInsideReaderView,
           let value = stringAttribute(kAXValueAttribute, of: element),
           !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return element
        }
        for child in elementsAttribute(kAXChildrenAttribute, of: element) {
            if let found = findPageElement(in: child, depth: depth + 1,
                                           insideReaderView: isInsideReaderView) {
                return found
            }
        }
        return nil
    }

    private func elementAttribute(_ attribute: String, of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let found = value, CFGetTypeID(found) == AXUIElementGetTypeID()
        else { return nil }
        return (found as! AXUIElement)
    }

    private func frame(of element: AXUIElement) -> CGRect? {
        var value: CFTypeRef?
        var rect = CGRect.zero
        guard AXUIElementCopyAttributeValue(element, "AXFrame" as CFString, &value) == .success,
              let found = value, CFGetTypeID(found) == AXValueGetTypeID(),
              AXValueGetValue(found as! AXValue, .cgRect, &rect)
        else { return nil }
        return rect
    }

    private func stringAttribute(_ attribute: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success
        else { return nil }
        return value as? String
    }

    private func elementsAttribute(_ attribute: String, of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let elements = value as? [AXUIElement]
        else { return [] }
        return elements
    }
}
