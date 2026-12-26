import SwiftUI

/// 3×3 方位罗盘：中心是正视图，四周按环绕关系排 8 个方位，第三行中间留一格说明。
///
/// 每格直接展示该方位的整图缩略，所以用户不用读文字也知道点下去会看到什么。
struct AngleCompass: View {
    let combo: TryOn2DCombo?
    let current: TryOn2DViewAngle
    var onPick: (TryOn2DViewAngle) -> Void

    private let cellWidth: CGFloat = 64
    private let cellHeight: CGFloat = 82

    var body: some View {
        VStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { column in
                        if let angle = Self.angle(row: row, column: column) {
                            angleCell(angle)
                        } else if row == 2, column == 1 {
                            noteCell
                        } else {
                            Color.clear.frame(width: cellWidth, height: cellHeight)
                        }
                    }
                }
            }
        }
        .padding(9)
        .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(FitRoomTheme.ink.opacity(0.08))
        )
        .shadow(color: .black.opacity(0.16), radius: 22, x: 0, y: 10)
        .accessibilityIdentifier("angleCompass")
    }

    private static func angle(row: Int, column: Int) -> TryOn2DViewAngle? {
        TryOn2DViewAngle.allCases.first { $0.compassCell.row == row && $0.compassCell.column == column }
    }

    private func angleCell(_ angle: TryOn2DViewAngle) -> some View {
        Button {
            onPick(angle)
        } label: {
            ZStack {
                Color.white
                if let combo, let image = TryOn2DLibrary.image(for: combo, angle: angle) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: cellWidth, height: cellHeight)
                        .clipped()
                        .opacity(angle == current ? 1 : 0.82)
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(FitRoomTheme.secondary)
                }

                VStack {
                    Spacer()
                    Text(angle.shortTitle)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.55), in: Capsule())
                        .padding(.bottom, 5)
                }
            }
            .frame(width: cellWidth, height: cellHeight)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        angle == current ? FitRoomTheme.accent : FitRoomTheme.ink.opacity(0.06),
                        lineWidth: angle == current ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("angleCell-\(angle.rawValue)")
        .accessibilityLabel(angle.title)
    }

    private var noteCell: some View {
        VStack(spacing: 2) {
            Text("8")
                .font(.system(size: 15, weight: .semibold))
            Text("方位")
                .font(.system(size: 9.5))
        }
        .foregroundStyle(FitRoomTheme.secondary)
        .frame(width: cellWidth, height: cellHeight)
        .background(FitRoomTheme.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
