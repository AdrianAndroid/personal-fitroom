import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// 把 test-assets/garment-multiview 里的真实单品照做成两套纹理：
//   <id>-atlas.jpg  1152×768，左半正面、右半背面，给 3D 衣壳做平面投影
//   <id>-thumb.jpg  288×384，正面图，给衣橱列表当缩略图
// 运行：swift scripts/prepare-garment-textures.swift

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let source = root.appendingPathComponent("test-assets/garment-multiview")
let output = root.appendingPathComponent("apps/ios/FitRoom/Resources/Garments")

struct Item {
    let id: String
    let dir: String
    let front: String
    let back: String
}

let items: [Item] = [
    .init(id: "jeans", dir: "01-jeans", front: "front.jpg", back: "back.jpg"),
    .init(id: "blue-jacket", dir: "02-blue-jacket", front: "front.jpg", back: "back.jpg"),
    .init(id: "af1", dir: "03-sneakers", front: "three-quarter.jpg", back: "inner-side.jpg"),
    .init(id: "tabby26", dir: "04-leather-bag", front: "front.jpg", back: "back.jpg"),
    .init(id: "wayfarer", dir: "05-sunglasses", front: "front.jpg", back: "back.jpg"),
    .init(id: "vest", dir: "06-vest-360", front: "front.jpg", back: "back.jpg"),
    .init(id: "tan-trousers", dir: "07-tan-trousers", front: "front.jpg", back: "back.jpg"),
    .init(id: "orange-shorts", dir: "08-orange-shorts", front: "front.jpg", back: "back.jpg"),
    .init(id: "green-hoodie", dir: "09-green-hoodie", front: "front.jpg", back: "back.jpg"),
    .init(id: "olive-trench", dir: "10-olive-trench-coat", front: "front.jpg", back: "back.jpg"),
    .init(id: "aviator", dir: "11-aviator-sunglasses", front: "front.jpg", back: "back.jpg"),
    .init(id: "clubmaster", dir: "12-clubmaster-sunglasses", front: "front.jpg", back: "back.jpg"),
    .init(id: "airmax90", dir: "13-air-max-90", front: "three-quarter.jpg", back: "inner-side.jpg"),
    .init(id: "dunk-low", dir: "14-dunk-low", front: "three-quarter.jpg", back: "inner-side.jpg"),
    .init(id: "brooklyn28", dir: "15-brooklyn-bag", front: "front.jpg", back: "back.jpg"),
    .init(id: "swing-zip", dir: "16-swing-zip-bag", front: "front.jpg", back: "back.jpg"),
    .init(id: "gray-tshirt", dir: "17-gray-tshirt-360", front: "front.jpg", back: "back.jpg"),
    .init(id: "dark-henley", dir: "18-dark-henley-360", front: "front.jpg", back: "back.jpg")
]

func loadImage(_ url: URL) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}

let white = CGColor(red: 1, green: 1, blue: 1, alpha: 1)

/// 白底画布，等比缩放居中摆放，避免不同来源的构图比例把纹理拉变形
func letterbox(_ image: CGImage, canvas: CGSize, inset: CGFloat = 0.04) -> CGImage? {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: Int(canvas.width),
        height: Int(canvas.height),
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    ctx.setFillColor(white)
    ctx.fill(CGRect(origin: .zero, size: canvas))
    ctx.interpolationQuality = .high

    let pad = canvas.width * inset
    let box = CGRect(x: pad, y: pad, width: canvas.width - pad * 2, height: canvas.height - pad * 2)
    let scale = min(box.width / CGFloat(image.width), box.height / CGFloat(image.height))
    let drawSize = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
    let origin = CGPoint(
        x: box.midX - drawSize.width / 2,
        y: box.midY - drawSize.height / 2
    )
    ctx.draw(image, in: CGRect(origin: origin, size: drawSize))
    return ctx.makeImage()
}

func sideBySide(_ left: CGImage, _ right: CGImage, canvas: CGSize) -> CGImage? {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: Int(canvas.width),
        height: Int(canvas.height),
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    ctx.setFillColor(white)
    ctx.fill(CGRect(origin: .zero, size: canvas))
    ctx.interpolationQuality = .high
    ctx.draw(left, in: CGRect(x: 0, y: 0, width: canvas.width / 2, height: canvas.height))
    ctx.draw(right, in: CGRect(x: canvas.width / 2, y: 0, width: canvas.width / 2, height: canvas.height))
    return ctx.makeImage()
}

func writeJPEG(_ image: CGImage, to url: URL, quality: CGFloat) {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
        print("✗ 无法写入 \(url.lastPathComponent)")
        return
    }
    CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    if !CGImageDestinationFinalize(dest) {
        print("✗ 写入失败 \(url.lastPathComponent)")
    }
}

try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

let panel = CGSize(width: 576, height: 768)
let thumb = CGSize(width: 288, height: 384)
var built = 0

for item in items {
    let dir = source.appendingPathComponent(item.dir)
    guard let front = loadImage(dir.appendingPathComponent(item.front)) else {
        print("✗ \(item.id) 缺正面图 \(item.front)")
        continue
    }

    let backImage = loadImage(dir.appendingPathComponent(item.back)) ?? front
    guard let frontPanel = letterbox(front, canvas: panel),
          let backPanel = letterbox(backImage, canvas: panel),
          let atlas = sideBySide(frontPanel, backPanel, canvas: CGSize(width: panel.width * 2, height: panel.height)),
          let thumbnail = letterbox(front, canvas: thumb, inset: 0.02)
    else {
        print("✗ \(item.id) 合成失败")
        continue
    }

    writeJPEG(atlas, to: output.appendingPathComponent("\(item.id)-atlas.jpg"), quality: 0.82)
    writeJPEG(thumbnail, to: output.appendingPathComponent("\(item.id)-thumb.jpg"), quality: 0.78)
    built += 1
    print("✓ \(item.id)  atlas 1152×768  thumb 288×384")
}

print("\n完成 \(built)/\(items.count) 套，输出目录：\(output.path)")
