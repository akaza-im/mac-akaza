// 開発ビルド (AkazaDev.app) 用のアイコンを生成する。
//
//   swift scripts/make-dev-icon.swift <input> <output.png|output.tiff> [--banner]
//
// 元アイコン (緑背景に赤の「藜」) の背景色を黄色に置き換える。
// メニューバーの小さいアイコンでも配布版と見分けられるようにするため、
// 文字を足すのではなく背景色で区別する。--banner を付けると下部に「DEV」の帯も描く。
import AppKit

let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write(Data("usage: make-dev-icon.swift <input> <output> [--banner]\n".utf8))
    exit(1)
}
let inputPath = args[1]
let outputPath = args[2]
let drawBanner = args.contains("--banner")

guard let srcImage = NSImage(contentsOfFile: inputPath),
      let srcRep = srcImage.representations
        .compactMap({ $0 as? NSBitmapImageRep })
        .max(by: { $0.pixelsWide < $1.pixelsWide })
        ?? srcImage.tiffRepresentation.flatMap({ NSBitmapImageRep(data: $0) })
else {
    FileHandle.standardError.write(Data("cannot load \(inputPath)\n".utf8))
    exit(1)
}

let width = srcRep.pixelsWide
let height = srcRep.pixelsHigh
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32)
else { exit(1) }

struct RGB { var red: Double; var green: Double; var blue: Double }

func pixel(_ col: Int, _ row: Int) -> RGB {
    let color = srcRep.colorAt(x: col, y: row)?.usingColorSpace(.deviceRGB) ?? .black
    return RGB(red: Double(color.redComponent), green: Double(color.greenComponent), blue: Double(color.blueComponent))
}

// 背景色は左上の画素、文字色は緑成分が最も小さい画素とみなす
let background = pixel(0, 0)
var glyph = background
for row in 0..<height {
    for col in 0..<width {
        let src = pixel(col, row)
        if src.green < glyph.green { glyph = src }
    }
}

let devBackground = RGB(red: 0.98, green: 0.80, blue: 0.05)

// 各画素を「背景と文字の混色」とみなし、緑成分から混色比 ratio を求めて背景だけ差し替える
// (アンチエイリアスの縁に緑が残らないようにするため)
for row in 0..<height {
    for col in 0..<width {
        let src = pixel(col, row)
        let ratio = background.green == glyph.green
            ? 0 : min(max((background.green - src.green) / (background.green - glyph.green), 0), 1)
        let out = RGB(
            red: ratio * glyph.red + (1 - ratio) * devBackground.red,
            green: ratio * glyph.green + (1 - ratio) * devBackground.green,
            blue: ratio * glyph.blue + (1 - ratio) * devBackground.blue)
        rep.setColor(
            NSColor(deviceRed: out.red, green: out.green, blue: out.blue, alpha: 1), atX: col, y: row)
    }
}

if drawBanner {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let bannerHeight = CGFloat(height) * 0.2
    NSColor(white: 0.1, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: CGFloat(width), height: bannerHeight).fill()
    let font = NSFont.boldSystemFont(ofSize: bannerHeight * 0.7)
    let text = NSAttributedString(string: "DEV", attributes: [
        .font: font,
        .foregroundColor: NSColor.white
    ])
    let size = text.size()
    text.draw(at: NSPoint(x: (CGFloat(width) - size.width) / 2, y: (bannerHeight - size.height) / 2))
    NSGraphicsContext.restoreGraphicsState()
}

// 表示サイズ (pt) を画素数の半分 (144dpi, Retina の @2x 相当) にする (帯は画素座標で描くので、その後に設定する)。
// 既定の 72dpi のままだと 32px の画像が 32pt になり、メニューバーで大きく・ずれて描かれる。
// 元画像の 300dpi (約 7.7pt) では小さすぎるので、Google 日本語入力と同じ 32px = 16pt に揃える
rep.size = NSSize(width: CGFloat(width) / 2, height: CGFloat(height) / 2)

let data: Data?
if outputPath.hasSuffix(".tiff") || outputPath.hasSuffix(".tif") {
    data = rep.tiffRepresentation
} else {
    data = rep.representation(using: .png, properties: [:])
}
guard let data else { exit(1) }
do {
    try data.write(to: URL(fileURLWithPath: outputPath))
} catch {
    FileHandle.standardError.write(Data("cannot write \(outputPath): \(error)\n".utf8))
    exit(1)
}
