import CoreGraphics
import Testing
@testable import MyReadK2Bridge

struct PageImagesTests {
    /// A black page with white rectangles.
    private func components(_ rects: [CGRect]) -> [PageComponent] {
        let width = 400, height = 300
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        for rect in rects {
            for y in Int(rect.minY)..<Int(rect.maxY) {
                for x in Int(rect.minX)..<Int(rect.maxX) {
                    for channel in 0..<3 { rgba[(y * width + x) * 4 + channel] = 255 }
                }
            }
        }
        let mask = PageRegions.inkMask(
            rgba: rgba, width: width, height: height,
            ignoring: [CGRect(x: 0, y: 0, width: 60, height: 20)])
        return PageRegions.components(mask: mask, width: width, height: height)
    }

    private let textArea = CGRect(x: 40, y: 40, width: 320, height: 220)

    /// Dotted columns, like vertical text: narrow and far from solid.
    private var columns: [CGRect] {
        stride(from: 100, to: 300, by: 20).flatMap { x in
            stride(from: 60, to: 200, by: 13).map { y in
                CGRect(x: x, y: y, width: 10, height: 10)
            }
        }
    }

    @Test func placeholderIsOnlyAStandaloneWord() {
        #expect(ImagePlaceholder.count(in: "長谷敏司  画像 角川ｅ文庫") == 1)
        #expect(ImagePlaceholder.count(in: "画像処理の本です。") == 0)
        #expect(ImagePlaceholder.isImageOnly("画像"))
        #expect(!ImagePlaceholder.isImageOnly("画像 本文"))
        #expect(!ImagePlaceholder.isImageOnly(""))
    }

    @Test func picturesAmongTextAreCutOutInReadingOrder() {
        let right = CGRect(x: 330, y: 80, width: 30, height: 30)
        let left = CGRect(x: 40, y: 80, width: 30, height: 30)
        let found = PageRegions.pictures(
            in: components(columns + [left, right]), textArea: textArea,
            imageOnly: false, rightToLeft: true)
        #expect(found == [right, left])
    }

    @Test func thinSolidOrnamentIsAPicture() {
        let ornament = CGRect(x: 60, y: 50, width: 16, height: 200)
        let found = PageRegions.pictures(
            in: components(columns + [ornament]), textArea: textArea,
            imageOnly: false, rightToLeft: true)
        #expect(found == [ornament])
    }

    @Test func unlocatedPictureShowsTheTextArea() {
        let found = PageRegions.pictures(
            in: components(columns), textArea: textArea,
            imageOnly: false, rightToLeft: true)
        #expect(found == [textArea])
    }

    @Test func picturePageKeepsLabelsButNotTheRunningHeader() {
        let figure = CGRect(x: 100, y: 80, width: 120, height: 100)
        let label = CGRect(x: 240, y: 190, width: 12, height: 10)
        let header = CGRect(x: 180, y: 10, width: 40, height: 10)
        let windowButtons = CGRect(x: 8, y: 8, width: 14, height: 10)
        let found = PageRegions.pictures(
            in: components([figure, label, header, windowButtons]),
            textArea: textArea, imageOnly: true, rightToLeft: true)
        #expect(found == [figure.union(label)])
    }

    @Test func titleBarIsNotAPicture() {
        let figure = CGRect(x: 100, y: 80, width: 120, height: 100)
        let titleBar = CGRect(x: 0, y: 0, width: 400, height: 28)
        let page = PageRegions.withoutTitleBar(components([figure, titleBar]), width: 400)
        #expect(PageRegions.pictures(in: page, textArea: textArea,
                                     imageOnly: true, rightToLeft: true) == [figure])
        let cover = CGRect(x: 5, y: 0, width: 390, height: 290)
        #expect(PageRegions.withoutTitleBar(components([cover]), width: 400).count == 1)
    }

    @Test func ditheringDoesNotRenameAPicture() {
        let rects = [CGRect(x: 10, y: 10, width: 100, height: 100)]
        let shifted = [CGRect(x: 10, y: 9, width: 100, height: 101)]
        let page = [UInt8](repeating: 100, count: 40_000)
        let dithered = page.enumerated().map { $0.offset % 3 == 0 ? $0.element + 1 : $0.element }
        var other = page
        for index in 0..<400 { other[index] = 200 }
        var names = PictureNames()
        let first = names.name(of: rects) { _ in page }
        #expect(names.name(of: shifted) { _ in dithered } == first)
        #expect(names.name(of: rects) { _ in other } != first)
        #expect(names.name(of: rects) { _ in page } == first)
        #expect(names.name(of: rects + rects) { _ in page + page } != first)
    }

    @Test func pictureDigestSeparatesOtherwiseIdenticalPages() {
        var first = KindlePage(text: "画像", identifier: "", start: nil, end: nil)
        var second = first
        first.imageDigest = "a"
        second.imageDigest = "b"
        #expect(first.fingerprint != second.fingerprint)
    }
}
