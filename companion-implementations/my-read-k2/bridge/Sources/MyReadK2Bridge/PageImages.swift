import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Kindle.app exposes a picture in its page text as a lone "画像" token.  The
/// accessibility tree gives no position for it, so the picture has to be cut
/// out of the rendered window.
enum ImagePlaceholder {
    static let word = "画像"

    private static func tokens(_ text: String) -> [Substring] {
        text.split(whereSeparator: \.isWhitespace)
    }

    /// The same word inside running text ("画像処理") is not a placeholder.
    static func count(in text: String) -> Int {
        tokens(text).filter { $0 == word }.count
    }

    static func isImageOnly(_ text: String) -> Bool {
        let all = tokens(text)
        return !all.isEmpty && all.allSatisfy { $0 == word }
    }
}

/// One connected patch of ink.
struct PageComponent {
    let box: CGRect
    /// Number of ink pixels inside BOX.
    let ink: Int

    /// A filled bar or block, such as a section ornament: narrower than a
    /// picture, but far denser than a column or line of glyphs.
    var isSolidBar: Bool {
        min(box.width, box.height) >= 12 && max(box.width, box.height) >= 48
            && CGFloat(ink) >= 0.8 * box.width * box.height
    }
}

/// Picture detection on a window bitmap with one pixel per point.
enum PageRegions {
    /// Glyphs, ruby and vertical text columns stay narrower than this.
    static let minimumSide = 24
    /// Upper bound, so a page holding only a large picture still qualifies.
    static let maximumSide = 64

    /// Mark pixels that differ from the page background.  The background is the
    /// most common colour of the left and right window edges, which follows the
    /// Kindle theme.  Pixels inside IGNORING (window buttons) are never ink.
    static func inkMask(rgba: [UInt8], width: Int, height: Int,
                        ignoring: [CGRect]) -> [Bool] {
        var histogram: [Int: (count: Int, offset: Int)] = [:]
        for y in 0..<height {
            for x in [0, width - 1] {
                let offset = (y * width + x) * 4
                let key = Int(rgba[offset] >> 3) << 10
                    | Int(rgba[offset + 1] >> 3) << 5 | Int(rgba[offset + 2] >> 3)
                histogram[key, default: (0, offset)].count += 1
            }
        }
        let background = histogram.values.max { $0.count < $1.count }?.offset ?? 0
        let reference = (0..<3).map { Int(rgba[background + $0]) }

        var mask = [Bool](repeating: false, count: width * height)
        for index in mask.indices {
            mask[index] = (0..<3).contains {
                abs(Int(rgba[index * 4 + $0]) - reference[$0]) > 16
            }
        }
        for rect in ignoring {
            let area = rect.integral.intersection(
                CGRect(x: 0, y: 0, width: width, height: height))
            guard !area.isNull else { continue }
            for y in Int(area.minY)..<Int(area.maxY) {
                for x in Int(area.minX)..<Int(area.maxX) { mask[y * width + x] = false }
            }
        }
        return mask
    }

    /// Bounding boxes of connected ink, joining pixels up to two points apart.
    static func components(mask: [Bool], width: Int, height: Int) -> [PageComponent] {
        var grown = mask
        for y in 0..<height {
            for x in 0..<width where mask[y * width + x] {
                for dy in max(y - 1, 0)...min(y + 1, height - 1) {
                    for dx in max(x - 1, 0)...min(x + 1, width - 1) {
                        grown[dy * width + dx] = true
                    }
                }
            }
        }

        var seen = [Bool](repeating: false, count: mask.count)
        var found: [PageComponent] = []
        var stack: [Int] = []
        for start in grown.indices where grown[start] && !seen[start] {
            var minX = width, minY = height, maxX = -1, maxY = -1, ink = 0
            seen[start] = true
            stack.append(start)
            while let index = stack.popLast() {
                let x = index % width, y = index / width
                if mask[index] {
                    ink += 1
                    minX = min(minX, x); maxX = max(maxX, x)
                    minY = min(minY, y); maxY = max(maxY, y)
                }
                for ny in max(y - 1, 0)...min(y + 1, height - 1) {
                    for nx in max(x - 1, 0)...min(x + 1, width - 1) {
                        let next = ny * width + nx
                        if grown[next] && !seen[next] {
                            seen[next] = true
                            stack.append(next)
                        }
                    }
                }
            }
            if maxX >= 0 {
                found.append(PageComponent(
                    box: CGRect(x: minX, y: minY,
                                width: maxX - minX + 1, height: maxY - minY + 1),
                    ink: ink))
            }
        }
        return found
    }

    /// Leave out the title bar, a full-width strip along the top edge which
    /// differs from a dark page.  A full-window picture touching the top edge is
    /// one much taller component and stays.
    static func withoutTitleBar(_ components: [PageComponent],
                                width: Int) -> [PageComponent] {
        components.filter {
            !($0.box.minY <= 2 && $0.box.height <= 60
                && $0.box.width >= 0.9 * CGFloat(width))
        }
    }

    /// Return the picture rectangles of a page.
    ///
    /// An image-only page becomes one rectangle: every large component plus any
    /// small parts (labels of a diagram) inside TEXT_AREA's vertical range, which
    /// leaves out Kindle's running header and footer.  On a mixed page only
    /// large components and solid bars are pictures, in reading order; without
    /// one (a tiny inline glyph image), the whole text area is returned.
    static func pictures(in components: [PageComponent], textArea: CGRect,
                         imageOnly: Bool, rightToLeft: Bool) -> [CGRect] {
        let sides = components.map { Int(min($0.box.width, $0.box.height)) }
            .filter { $0 >= 4 }.sorted()
        let typical = sides.isEmpty ? 0 : sides[sides.count / 2]
        let threshold = CGFloat(min(max(minimumSide, typical * 22 / 10), maximumSide))
        func isPicture(_ component: PageComponent) -> Bool {
            min(component.box.width, component.box.height) >= threshold
                || component.isSolidBar
        }

        if imageOnly {
            let parts = components.filter {
                isPicture($0)
                    || ($0.box.midY >= textArea.minY && $0.box.midY <= textArea.maxY)
            }.map(\.box)
            guard let first = parts.first else { return [] }
            return [parts.dropFirst().reduce(first) { $0.union($1) }]
        }

        var pictures = components.filter(isPicture).map(\.box)
        var merged = true
        while merged {
            merged = false
            search: for i in pictures.indices {
                for j in pictures.indices where j > i {
                    if pictures[i].insetBy(dx: -8, dy: -8).intersects(pictures[j]) {
                        pictures[i] = pictures[i].union(pictures[j])
                        pictures.remove(at: j)
                        merged = true
                        break search
                    }
                }
            }
        }
        if pictures.isEmpty { return [textArea] }
        return pictures.sorted { a, b in
            if a.maxY <= b.minY { return true }
            if b.maxY <= a.minY { return false }
            return rightToLeft ? a.minX > b.minX : a.minX < b.minX
        }
    }
}

/// Where the page is on screen, in global points.
struct PageGeometry {
    let processIdentifier: pid_t
    let window: CGRect
    let textArea: CGRect
    /// Buttons (window, page turn, bookmark) and title, which overlap a
    /// full-window picture and come and go with the pointer.
    let chrome: [CGRect]
}

struct PageImage {
    let type: String
    let data: Data
    let width: Int
    let height: Int

    var json: JSONValue {
        .object([
            "type": .string(type),
            "data": .string(data.base64EncodedString()),
            "width": .number(Double(width)),
            "height": .number(Double(height))
        ])
    }
}

/// macOS dithers colors anew for every capture, so an unchanged page differs by
/// one level in many pixels.  Exact comparison would never find it unchanged.
enum PagePixels {
    static func look(alike first: [UInt8], _ second: [UInt8]) -> Bool {
        guard first.count == second.count else { return false }
        let allowed = first.count / 5000
        var different = 0
        return first.withUnsafeBufferPointer { a in
            second.withUnsafeBufferPointer { b in
                for index in 0..<a.count where abs(Int(a[index]) - Int(b[index])) > 8 {
                    different += 1
                    if different > allowed { return false }
                }
                return true
            }
        }
    }
}

/// Gives the same name to every capture of the same pictures.
struct PictureNames {
    private var known: [(rects: [CGRect], pixels: [UInt8], name: String)] = []

    /// PIXELS returns the pixels of the given rectangles in the new capture.
    mutating func name(of rects: [CGRect], pixels: ([CGRect]) -> [UInt8]) -> String {
        if let index = known.firstIndex(where: { entry in
            entry.rects.count == rects.count
                && zip(entry.rects, rects).allSatisfy { old, new in
                    abs(old.minX - new.minX) <= 2 && abs(old.minY - new.minY) <= 2
                        && abs(old.maxX - new.maxX) <= 2 && abs(old.maxY - new.maxY) <= 2
                }
                && PagePixels.look(alike: entry.pixels, pixels(entry.rects))
        }) {
            let entry = known.remove(at: index)
            known.append(entry)
            return entry.name
        }
        let data = pixels(rects)
        let name = KindlePage.hex(SHA256.hash(data: data))
        known.append((rects, data, name))
        // Enough for the displayed page and the pages cached around it.
        if known.count > 8 { known.removeFirst() }
        return name
    }
}

/// One rendered window and its downscaled copy used for analysis.
struct PageSnapshot {
    let image: CGImage
    let width: Int
    let height: Int
    let rgba: [UInt8]

    static let permissionCode = "SCREEN_RECORDING_PERMISSION_REQUIRED"

    /// Capture Kindle's window, even when other windows cover it.  The PNG made
    /// by screencapture is read into memory and removed at once.
    static func capture(_ geometry: PageGeometry) throws -> PageSnapshot {
        guard CGPreflightScreenCaptureAccess() else {
            throw BridgeFailure(
                code: permissionCode,
                message: "Allow Emacs in Screen Recording to show Kindle pictures.")
        }
        let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID)
            as? [[String: Any]] ?? []
        let match = list.first { entry in
            guard entry[kCGWindowOwnerPID as String] as? pid_t == geometry.processIdentifier,
                  entry[kCGWindowLayer as String] as? Int == 0,
                  let bounds = entry[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds)
            else { return false }
            return abs(rect.minX - geometry.window.minX) < 2
                && abs(rect.minY - geometry.window.minY) < 2
                && abs(rect.width - geometry.window.width) < 2
                && abs(rect.height - geometry.window.height) < 2
        }
        guard let number = match?[kCGWindowNumber as String] as? Int else {
            throw BridgeFailure(code: "IMAGE_CAPTURE_FAILED",
                                message: "The Kindle.app window was not found.")
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("my-read-k2-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l\(number)", url.path]
        // Standard output carries the bridge protocol.
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()

        let width = Int(geometry.window.width.rounded())
        let height = Int(geometry.window.height.rounded())
        guard process.terminationStatus == 0,
              let data = try? Data(contentsOf: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let rgba = pixels(image, width: width, height: height)
        else {
            throw BridgeFailure(code: "IMAGE_CAPTURE_FAILED",
                                message: "Could not capture the Kindle.app window.")
        }
        return PageSnapshot(image: image, width: width, height: height, rgba: rgba)
    }

    /// Capture until two consecutive frames agree, so a picture which is still
    /// being drawn is not kept.
    static func stable(_ geometry: PageGeometry) throws -> PageSnapshot {
        var previous = try capture(geometry)
        for _ in 0..<3 {
            Thread.sleep(forTimeInterval: 0.12)
            let current = try capture(geometry)
            if PagePixels.look(alike: current.rgba, previous.rgba) { return current }
            previous = current
        }
        return previous
    }

    private static func pixels(_ image: CGImage, width: Int, height: Int) -> [UInt8]? {
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = rgba.withUnsafeMutableBytes { buffer -> Bool in
            guard width > 0, height > 0, let context = CGContext(
                data: buffer.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? rgba : nil
    }

    /// Picture rectangles in window-relative points.
    func pictureRects(_ geometry: PageGeometry, text: String) -> [CGRect] {
        func local(_ rect: CGRect) -> CGRect {
            rect.offsetBy(dx: -geometry.window.minX, dy: -geometry.window.minY)
        }
        let mask = PageRegions.inkMask(rgba: rgba, width: width, height: height,
                                       ignoring: geometry.chrome.map(local))
        // Japanese pages are usually set vertically, from right to left.
        let japanese = text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) }
        return PageRegions.pictures(
            in: PageRegions.withoutTitleBar(
                PageRegions.components(mask: mask, width: width, height: height),
                width: width),
            textArea: local(geometry.textArea),
            imageOnly: ImagePlaceholder.isImageOnly(text),
            rightToLeft: japanese)
    }

    private func crop(_ rect: CGRect) -> CGImage? {
        let scaleX = CGFloat(image.width) / CGFloat(width)
        let scaleY = CGFloat(image.height) / CGFloat(height)
        let area = rect.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !area.isNull else { return nil }
        return image.cropping(to: CGRect(
            x: area.minX * scaleX, y: area.minY * scaleY,
            width: area.width * scaleX, height: area.height * scaleY).integral)
    }

    /// Encode RECT at full resolution: PNG, or JPEG when the PNG is large.
    func picture(_ rect: CGRect) -> PageImage? {
        guard let cropped = crop(rect) else { return nil }
        func encode(_ type: UTType) -> Data? {
            let data = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(
                data, type.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(
                destination, cropped,
                [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
            return CGImageDestinationFinalize(destination) ? data as Data : nil
        }
        var type = "png"
        var data = encode(.png)
        if (data?.count ?? 0) > 300_000, let smaller = encode(.jpeg) {
            type = "jpeg"
            data = smaller
        }
        guard let data else { return nil }
        let scale = CGFloat(image.width) / CGFloat(width)
        return PageImage(type: type, data: data,
                         width: Int((CGFloat(cropped.width) / scale).rounded()),
                         height: Int((CGFloat(cropped.height) / scale).rounded()))
    }

    /// Raw analysis pixels of RECTS, identifying which pictures are displayed.
    func pixelBytes(of rects: [CGRect]) -> [UInt8] {
        var data: [UInt8] = []
        for rect in rects {
            let area = rect.integral.intersection(
                CGRect(x: 0, y: 0, width: width, height: height))
            guard !area.isNull else { continue }
            for y in Int(area.minY)..<Int(area.maxY) {
                let start = (y * width + Int(area.minX)) * 4
                data.append(contentsOf: rgba[start..<(start + Int(area.width) * 4)])
            }
        }
        return data
    }
}
