// 把若干件真实单品的正面图拼成一张竖版 2:3 参考图，供换装 API 使用。
//
// 用法：
//   swift scripts/compose-outfit-reference.swift \
//     --out /tmp/outfit-ref.png \
//     --garments gray-tshirt jeans af1
//
// 输入取 apps/ios/FitRoom/Resources/Garments/<id>-atlas.jpg 的左半（正面）。
// 输出画幅固定 1024×1536：换装接口的输出宽高比会跟随参考图，必须是 2:3 竖版。

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let canvasWidth = 1024
let canvasHeight = 1536

func fail(_ message: String) -> Never {
    FileHandle.standardError.write("[compose] \(message)\n".data(using: .utf8)!)
    exit(1)
}

var outputPath: String?
var garmentIDs: [String] = []
var args = Array(CommandLine.arguments.dropFirst())
while !args.isEmpty {
    let arg = args.removeFirst()
    switch arg {
    case "--out":
        guard !args.isEmpty else { fail("--out 需要路径") }
        outputPath = args.removeFirst()
    case "--garments":
        while let next = args.first, !next.hasPrefix("--") {
            garmentIDs.append(args.removeFirst())
        }
    default:
        fail("未知参数 \(arg)")
    }
}

guard let outputPath, !garmentIDs.isEmpty else {
    fail("用法：swift scripts/compose-outfit-reference.swift --out <png> --garments <id> [id ...]")
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let garmentsDir = root.appendingPathComponent("apps/ios/FitRoom/Resources/Garments")

/// 读取图集左半（正面），返回 CGImage
func frontImage(_ id: String) -> CGImage {
    let url = garmentsDir.appendingPathComponent("\(id)-atlas.jpg")
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        fail("读不到 \(url.path)")
    }
    let half = CGRect(x: 0, y: 0, width: image.width / 2, height: image.height)
    guard let cropped = image.cropping(to: half) else { fail("裁剪失败 \(id)") }
    return cropped
}

guard let context = CGContext(
    data: nil,
    width: canvasWidth,
    height: canvasHeight,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
) else {
    fail("创建画布失败")
}

context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
context.fill(CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))

// 每件占一条横向带，带内等比缩放居中，四周留 6% 内边距
let slotHeight = canvasHeight / garmentIDs.count
let padding: CGFloat = 0.06

for (index, id) in garmentIDs.enumerated() {
    let image = frontImage(id)
    let slot = CGRect(
        x: 0,
        y: CGFloat(canvasHeight - (index + 1) * slotHeight),
        width: CGFloat(canvasWidth),
        height: CGFloat(slotHeight)
    )
    let availableWidth = slot.width * (1 - padding * 2)
    let availableHeight = slot.height * (1 - padding * 2)
    let scale = min(
        availableWidth / CGFloat(image.width),
        availableHeight / CGFloat(image.height)
    )
    let drawWidth = CGFloat(image.width) * scale
    let drawHeight = CGFloat(image.height) * scale
    let drawRect = CGRect(
        x: slot.midX - drawWidth / 2,
        y: slot.midY - drawHeight / 2,
        width: drawWidth,
        height: drawHeight
    )
    context.draw(image, in: drawRect)
}

guard let composed = context.makeImage() else { fail("合成失败") }
let outURL = URL(fileURLWithPath: outputPath)
guard let destination = CGImageDestinationCreateWithURL(
    outURL as CFURL,
    UTType.png.identifier as CFString,
    1,
    nil
) else {
    fail("无法写入 \(outputPath)")
}
CGImageDestinationAddImage(destination, composed, nil)
guard CGImageDestinationFinalize(destination) else { fail("写文件失败") }

print("已生成 \(outputPath)（\(canvasWidth)×\(canvasHeight)，\(garmentIDs.count) 件：\(garmentIDs.joined(separator: ", "))）")
