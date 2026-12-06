import AppKit
import XCTest

/// A decoded PNG as top-down RGBA bytes.
struct Pixels {
    let width: Int
    let height: Int
    let pointSize: NSSize
    let rgba: [UInt8]

    func isDark(_ x: Int, _ y: Int) -> Bool {
        let i = (y * width + x) * 4
        return Int(rgba[i]) + Int(rgba[i + 1]) + Int(rgba[i + 2]) < 384
    }

    func darkCount(x xs: Range<Int>, y ys: Range<Int>) -> Int {
        var n = 0
        for y in ys { for x in xs where isDark(x, y) { n += 1 } }
        return n
    }

    var darkCount: Int { darkCount(x: 0..<width, y: 0..<height) }

    /// How many pixels differ in darkness from another image of the same size.
    func darkMismatches(_ other: Pixels) -> Int {
        var n = 0
        for y in 0..<height { for x in 0..<width where isDark(x, y) != other.isDark(x, y) { n += 1 } }
        return n
    }
}

func decode(_ png: Data, file: StaticString = #filePath, line: UInt = #line) throws -> Pixels {
    let rep = try XCTUnwrap(NSBitmapImageRep(data: png), file: file, line: line)
    let image = try XCTUnwrap(rep.cgImage, file: file, line: line)
    let w = image.width, h = image.height
    var buffer = [UInt8](repeating: 0, count: w * h * 4)
    try buffer.withUnsafeMutableBytes { raw in
        let ctx = try XCTUnwrap(CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), file: file, line: line)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    }
    return Pixels(width: w, height: h, pointSize: rep.size, rgba: buffer)
}
