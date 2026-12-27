import SwiftUI

/// 我的造型详情：8 个方位逐张翻看、存相册、分享。
/// 这里只展示用户自己导入的整人图，不反推单品配方。
struct MyLookDetailView: View {
    let look: WardrobeItem

    @Environment(\.dismiss) private var dismiss
    @State private var angle: TryOn2DViewAngle = .front
    @State private var notice: String?

    private var availableAngles: [TryOn2DViewAngle] {
        TryOn2DViewAngle.allCases.filter { look.view($0) != nil }
    }

    private var image: UIImage? {
        guard let hit = ItemRepository.shared.imageURL(for: look, angle: angle) else { return nil }
        return UIImage(contentsOfFile: hit.url.path)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                ZStack {
                    Color.white
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .accessibilityIdentifier("myLookImage")
                    } else {
                        Text("这张图读不出来")
                            .font(.footnote)
                            .foregroundStyle(FitRoomTheme.secondary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(FitRoomTheme.ink.opacity(0.06))
                )

                HStack(spacing: 8) {
                    stepButton(forward: false)
                    Text(angle.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(FitRoomTheme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityIdentifier("myLookAngle")
                    stepButton(forward: true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
            .background(FitRoomTheme.background.ignoresSafeArea())
            .navigationTitle(look.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if let image {
                            UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                            notice = "已保存到相册"
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                    .disabled(image == nil)
                    .accessibilityIdentifier("myLookSave")
                }
            }
            .alert("完成", isPresented: Binding(
                get: { notice != nil },
                set: { if !$0 { notice = nil } }
            )) {
                Button("好", role: .cancel) { notice = nil }
            } message: {
                Text(notice ?? "")
            }
            .onAppear {
                if let first = availableAngles.first { angle = first }
            }
        }
    }

    private func stepButton(forward: Bool) -> some View {
        Button {
            guard !availableAngles.isEmpty else { return }
            let index = availableAngles.firstIndex(of: angle) ?? 0
            let next = forward
                ? (index + 1) % availableAngles.count
                : (index - 1 + availableAngles.count) % availableAngles.count
            angle = availableAngles[next]
        } label: {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(FitRoomTheme.ink)
                .frame(width: 56, height: 46)
                .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(forward ? "myLookNext" : "myLookPrev")
    }
}
