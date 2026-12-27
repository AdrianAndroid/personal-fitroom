import SwiftUI

/// 录入空槽里的方位示意图：**代码绘制，不读任何图片文件**。
///
/// 包里没有示例照片，所以用剪影 + 虚线框 + 方位角度表达「这一格该放什么样的图」：
/// - 人像：整人剪影按方位旋转（正 0° / 右前 45° / 右 90° …），外面一圈全身虚线框；
/// - 衣服：按槽位画衣型剪影，背面镜像翻转，下方标「正面图 / 背面图」。
struct TryOn2DGuideGlyph: View {
    /// true = 人像（整人剪影按方位旋转）；false = 衣服（按槽位画衣型）
    let isAvatar: Bool
    /// 衣服的槽位；人像时传 .top 即可（不参与绘制）
    var slot: GarmentSlot = .top
    let angle: TryOn2DViewAngle
    var tint: Color = FitRoomTheme.ink

    /// 方位序号 × 45°：正面朝观众是 0°
    private var rotation: Double {
        Double(TryOn2DViewAngle.allCases.firstIndex(of: angle) ?? 0) * 45
    }

    private var symbol: String {
        isAvatar ? "figure.stand" : slot.symbolName
    }

    private var caption: String {
        isAvatar ? angle.shortTitle + " · 全身" : (angle == .front ? "正面图" : "背面图")
    }

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack {
                RoundedRectangle(cornerRadius: side * 0.10, style: .continuous)
                    .strokeBorder(
                        style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                    )
                    .foregroundStyle(tint.opacity(0.18))
                    .padding(side * 0.10)

                Image(systemName: symbol)
                    .resizable()
                    .scaledToFit()
                    .frame(width: side * (isAvatar ? 0.46 : 0.52))
                    .foregroundStyle(tint.opacity(0.24))
                    .rotationEffect(.degrees(isAvatar ? rotation : 0))
                    .rotation3DEffect(
                        .degrees(!isAvatar && angle == .back ? 180 : 0),
                        axis: (x: 0, y: 1, z: 0)
                    )

                VStack {
                    Spacer()
                    Text(caption)
                        .font(.system(size: max(8, side * 0.075), weight: .medium))
                        .foregroundStyle(tint.opacity(0.45))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.bottom, side * 0.06)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
