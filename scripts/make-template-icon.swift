// 配布版のメニューバー用アイコン (テンプレート画像) を生成する。
//
//   swift scripts/make-template-icon.swift resources/akaza.png resources/akaza-menu.tiff
//
// 元アイコン (緑背景に赤の「藜」) から背景を抜き、文字の形だけを黒 + アルファで残す。
// macOS はテンプレート画像をアルファだけ見てメニューバーの色で塗るので、
// 背景が不透明なままだと、ただの四角になってしまう。
// 出力は 16pt の 1x (16px) と 2x (32px) を持つ TIFF。
import AppKit

let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write(Data("usage: make-template-icon.swift <input> <output.tiff>\n".utf8))
    exit(1)
}

guard let srcImage = NSImage(contentsOfFile: args[1]),
      let srcRep = srcImage.representations
        .compactMap({ $0 as? NSBitmapImageRep })
        .max(by: { $0.pixelsWide < $1.pixelsWide })
else {
    FileHandle.standardError.write(Data("cannot load \(args[1])\n".utf8))
    exit(1)
}

let width = srcRep.pixelsWide
let height = srcRep.pixelsHigh

func green(_ col: Int, _ row: Int) -> Double {
    Double(srcRep.colorAt(x: col, y: row)?.usingColorSpace(.deviceRGB)?.greenComponent ?? 0)
}

// 背景色は左上の画素、文字色は緑成分が最も小さい画素とみなし、緑成分から文字の濃さ (0...1) を求める
let backgroundGreen = green(0, 0)
var glyphGreen = backgroundGreen
for row in 0..<height {
    for col in 0..<width {
        glyphGreen = min(glyphGreen, green(col, row))
    }
}
guard backgroundGreen > glyphGreen else { exit(1) }

guard let mask = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32)
else { exit(1) }

// 文字の外接矩形も求めて、余白を詰めてアイコンいっぱいに描く
var minX = width, minY = height, maxX = -1, maxY = -1
for row in 0..<height {
    for col in 0..<width {
        let alpha = min(max((backgroundGreen - green(col, row)) / (backgroundGreen - glyphGreen), 0), 1)
        mask.setColor(NSColor(deviceRed: 0, green: 0, blue: 0, alpha: alpha), atX: col, y: row)
        if alpha > 0.5 {
            minX = min(minX, col); maxX = max(maxX, col)
            minY = min(minY, row); maxY = max(maxY, row)
        }
    }
}
guard maxX >= minX else { exit(1) }

// colorAt の y は上から、描画座標の y は下からなので反転する
let side = Double(max(maxX - minX, maxY - minY) + 1) * 1.04
let crop = NSRect(
    x: Double(minX + maxX + 1) / 2 - side / 2,
    y: Double(height) - Double(minY + maxY + 1) / 2 - side / 2,
    width: side, height: side)

let maskImage = NSImage(size: NSSize(width: width, height: height))
maskImage.addRepresentation(mask)

let pointSize = NSSize(width: 16, height: 16)
var reps: [NSBitmapImageRep] = []
for pixels in [16, 32] {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: pixels * 4, bitsPerPixel: 32)
    else { exit(1) }
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)
    context?.imageInterpolation = .high
    NSGraphicsContext.current = context
    maskImage.draw(
        in: NSRect(x: 0, y: 0, width: pixels, height: pixels),
        from: crop, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    rep.size = pointSize
    reps.append(rep)
}

guard let data = NSBitmapImageRep.tiffRepresentationOfImageReps(in: reps, using: .none, factor: 0) else { exit(1) }
do {
    try data.write(to: URL(fileURLWithPath: args[2]))
} catch {
    FileHandle.standardError.write(Data("cannot write \(args[2]): \(error)\n".utf8))
    exit(1)
}
