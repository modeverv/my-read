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
    private var pictureNames = PictureNames()
    /// The window last seen with a page; its element stays usable from any Space.
    private var readerWindow: AXUIElement?
    /// The page Kindle went back to without showing it; see `turnBackUnseen`.
    private var unshownPage: KindlePage?
    /// Names the displayed picture page while Kindle draws nothing.
    private var unseenPicture: String?
    /// The page after each page seen, by fingerprint.
    private var followers: [String: KindlePage] = [:]
    private var predecessors: [String: KindlePage] = [:]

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
        readerWindow = nil
        unshownPage = nil
        unseenPicture = nil
        followers = [:]
        predecessors = [:]
        _ = try capturePage()
        return [
            "targetId": .string(String(running.processIdentifier)),
            "title": .string(KindleBookCatalog.currentTitle() ?? "Kindle.app"),
            "url": .string("kindle-app://reader")
        ]
    }

    func capturePage() throws -> KindlePage {
        guard appElement != nil else {
            throw BridgeFailure(code: "TARGET_DISCONNECTED", message: "Attach to Kindle.app first.")
        }
        guard let pageElement = findPageElement() else {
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
        if let unshownPage {
            if !isSettled() { return unshownPage }
            self.unshownPage = nil
        }
        let positions = KindlePage.positions(from: identifier)
        var page = KindlePage(text: text, identifier: identifier,
                              start: positions.start, end: positions.end)
        // Without this, consecutive picture pages look like an unmoved page.
        // Without screen access the text alone identifies the page, as before.
        if ImagePlaceholder.isImageOnly(text), !isOnVisibleSpace() {
            if unseenPicture == nil { unseenPicture = pageLocation(pageElement) }
            page.imageDigest = unseenPicture
        } else if ImagePlaceholder.isImageOnly(text), (try? closeToolbar()) != nil,
           let geometry = geometry(of: pageElement),
           let snapshot = try? PageSnapshot.capture(geometry) {
            page.imageDigest = pictureNames.name(
                of: snapshot.pictureRects(geometry, text: text),
                pixels: snapshot.pixelBytes)
        }
        return page
    }

    /// Cut the pictures of PAGE, which must be the displayed page.
    func pageImages(_ page: KindlePage) throws -> [PageImage] {
        guard isOnVisibleSpace() else {
            // Kindle draws nothing there: the window still shows an older page.
            throw BridgeFailure(code: "KINDLE_NOT_VISIBLE",
                                message: "Kindle.app does not draw pictures on a hidden Space.")
        }
        try closeToolbar()
        guard let pageElement = findPageElement(),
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
        guard let application, let window = readerWindow,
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
        if keyCode != 53 { unseenPicture = nil }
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
        _ = try capturePage()  // finds the window which the keys are for
        makeWindowMain()
        try closeToolbar()
        let before = try capturePage()
        if direction == .previous && !isOnVisibleSpace() {
            return try turnBackUnseen(from: before, application: application,
                                      timeout: Double(timeoutMilliseconds) / 1000)
        }
        if direction == .next && !isOnVisibleSpace() {
            return try turnForwardUnseen(from: before, application: application,
                                         timeout: Double(timeoutMilliseconds) / 1000)
        }
        try post(direction.keyCode, to: application)

        let poll = max(pollMilliseconds, 25)
        let timeout = max(timeoutMilliseconds, poll)
        let requiredStableSamples = max(stableSamples, 1)
        // Reading a picture page takes far longer than one poll.
        let deadline = Date().addingTimeInterval(Double(timeout) / 1000)
        var lastChangedPage: KindlePage?
        var stableCount = 0
        while Date() < deadline || stableCount > 0 {
            Thread.sleep(forTimeInterval: Double(poll) / 1000.0)
            guard let page = try? capturePage(), page.fingerprint != before.fingerprint else {
                stableCount = 0
                lastChangedPage = nil
                continue
            }
            if page.fingerprint == lastChangedPage?.fingerprint {
                stableCount += 1
            } else {
                lastChangedPage = page
                stableCount = Date() < deadline ? 1 : 0
            }
            if stableCount >= requiredStableSamples {
                if direction == .next { remember(page, after: before) }
                return page
            }
        }
        throw BridgeFailure(
            code: "PAGE_DID_NOT_CHANGE",
            message: "Kindle.app did not change pages after the page-key event.")
    }

    /// False while Kindle's Space is not shown, for instance beside a full-screen
    /// Emacs.  Being covered by other windows does not count.
    private func isOnVisibleSpace() -> Bool {
        guard let appElement, let window = readerWindow else { return true }
        return elementsAttribute(kAXWindowsAttribute, of: appElement)
            .contains { CFEqual($0, window) }
    }

    /// Kindle drops keys while its window is not its main one, for instance after
    /// being hidden.  This neither activates Kindle nor changes the focus.
    private func makeWindowMain() {
        guard let window = readerWindow else { return }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXMainAttribute as CFString, &value) == .success,
              value as? Bool == false
        else { return }
        AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
        Thread.sleep(forTimeInterval: 0.2)
    }

    /// The application lists only the windows of the visible Space, so Kindle
    /// seems to have none while Emacs is full screen.  Its main window, and any
    /// window found before, can be reached from everywhere.
    private func findPageElement() -> AXUIElement? {
        guard let appElement else { return nil }
        let windows = [
            elementAttribute(kAXMainWindowAttribute, of: appElement),
            elementAttribute(kAXFocusedWindowAttribute, of: appElement),
            readerWindow
        ].compactMap { $0 } + elementsAttribute(kAXWindowsAttribute, of: appElement)
        for window in windows {
            if let page = findPageElement(in: window, depth: 1) {
                readerWindow = window
                return page
            }
        }
        return nil
    }

    private func isSettled() -> Bool {
        guard let window = readerWindow else { return true }
        return contains(Self.fullPageIdentifiers, in: window)
    }

    private func remember(_ page: KindlePage, after previous: KindlePage) {
        if followers.count > 200 {
            followers = [:]
            predecessors = [:]
        }
        followers[previous.fingerprint] = page
        predecessors[page.fingerprint] = previous
    }

    /// Picture pages expose the same text and are not drawn on a hidden Space.
    /// Kindle's toolbar still tells their page number.
    private func pageLocation(_ pageElement: AXUIElement) -> String? {
        guard let window = readerWindow else { return nil }
        makeWindowMain()
        if element("PageLocationText", in: window) == nil {
            AXUIElementPerformAction(pageElement, kAXPressAction as CFString)
            _ = wait(seconds: 1.5) { element("PageLocationText", in: window) != nil }
        }
        let label = element("PageLocationText", in: window).flatMap {
            stringAttribute(kAXValueAttribute, of: $0)
                ?? stringAttribute(kAXDescriptionAttribute, of: $0)
        }
        try? closeToolbar()
        return label.map { "location:" + $0 }
    }

    private func element(_ identifier: String, in element: AXUIElement,
                         depth: Int = 0) -> AXUIElement? {
        guard depth <= 10 else { return nil }
        if stringAttribute(kAXIdentifierAttribute, of: element) == identifier { return element }
        for child in elementsAttribute(kAXChildrenAttribute, of: element) {
            if let found = self.element(identifier, in: child, depth: depth + 1) { return found }
        }
        return nil
    }

    private func turnForwardUnseen(from before: KindlePage, application: NSRunningApplication,
                                   timeout: TimeInterval) throws -> KindlePage {
        try post(PageDirection.next.keyCode, to: application)
        Thread.sleep(forTimeInterval: 0.15)
        _ = wait(seconds: min(timeout, 1.5), until: isSettled)
        var page = try capturePage()
        // A picture page was told apart by its number already: no use waiting.
        if page.fingerprint == before.fingerprint && page.imageDigest == nil {
            _ = wait(seconds: min(timeout, 1.5)) {
                page = (try? capturePage()) ?? page
                return page.fingerprint != before.fingerprint
            }
        }
        guard page.fingerprint != before.fingerprint else {
            throw BridgeFailure(
                code: "PAGE_DID_NOT_CHANGE",
                message: "Kindle.app did not change pages after the page-key event.")
        }
        remember(page, after: before)
        return page
    }

    /// Go back one page while Kindle's Space is not shown.  Kindle then moves at
    /// once but never finishes the animation, and keeps exposing the old page.
    /// Going forward does finish: so go back twice and forward once.
    private func turnBackUnseen(from before: KindlePage, application: NSRunningApplication,
                                timeout: TimeInterval) throws -> KindlePage {
        for direction in [PageDirection.previous, .previous, .next] {
            try post(direction.keyCode, to: application)
            Thread.sleep(forTimeInterval: 0.1)
        }
        _ = wait(seconds: min(timeout, 1.5), until: isSettled)
        Thread.sleep(forTimeInterval: 0.1)
        let page = try capturePage()
        let atFirstPage = page.fingerprint == followers[before.fingerprint]?.fingerprint
        if page.fingerprint != before.fingerprint && !atFirstPage { return page }

        // The book starts here, so one of the steps back had no effect.  Going
        // back once more is right, but leaves the first page unshown.
        guard let first = atFirstPage ? before : predecessors[before.fingerprint] else {
            throw BridgeFailure(code: "PAGE_DID_NOT_CHANGE",
                                message: "Kindle.app did not show the previous page.")
        }
        try post(PageDirection.previous.keyCode, to: application)
        _ = wait(seconds: 0.5) { !isSettled() }
        unshownPage = first
        if atFirstPage {
            throw BridgeFailure(code: "PAGE_DID_NOT_CHANGE",
                                message: "Kindle.app is on the first page.")
        }
        return first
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
