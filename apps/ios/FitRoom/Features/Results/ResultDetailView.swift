import SwiftUI
import UIKit

/// 成品详情：8 方位大图 + 窄方位条 + 四个操作。
///
/// 规矩（见规格 `tryon-results-history`）：
/// - 不列单品清单（单品只在标题里）；
/// - 「存这张到相册」「分享这张」只作用于当前方位；
/// - **不提供「重新生成」**（那个入口只在 2D 试穿页画布右上角）；
/// - 删除要二次确认；
/// - 旧版迁入的历史成品：只能看/存/删，「回试穿继续改」禁用并说明原因。
struct ResultDetailView: View {
    @Bindable var model: StudioViewModel
    let result: SavedResult
    var onOpenInTryOn: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var angle: TryOn2DViewAngle = .front
    @State private var dragOffset: CGFloat = 0
    @State private var confirmingDelete = false
    @State private var savedNotice: String?

    private var completeness: ResultStore.Completeness {
        ResultStore.completeness(of: result.id)
    }

    private var currentImage: UIImage? {
        ResultStore.image(id: result.id, angle: angle)
    }

    private var missingAssets: Int {
        model.missingAssetCount(of: result)
    }

    private var hasAnyImage: Bool { completeness.hasAny }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                titleRow
                canvas
                angleBar
                noticeRow
                Spacer(minLength: 0)
                actionList
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .background(FitRoomTheme.background.ignoresSafeArea())
            .navigationTitle("成品")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .alert("删除这套成品？", isPresented: $confirmingDelete) {
            Button("删除", role: .destructive) {
                model.deleteResults(ids: [result.id])
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只删这套成品和它自己的 8 张图，不动衣橱素材。")
        }
        .alert("已保存", isPresented: Binding(
            get: { savedNotice != nil },
            set: { if !$0 { savedNotice = nil } }
        )) {
            Button("好", role: .cancel) { savedNotice = nil }
        } message: {
            Text(savedNotice ?? "")
        }
    }

    private var titleRow: some View {
        HStack(spacing: 8) {
            Text(result.title)
                .accessibilityIdentifier("resultDetailTitle")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(FitRoomTheme.ink)
                .lineLimit(1)
            if result.isLegacy {
                Text("旧版")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(FitRoomTheme.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(FitRoomTheme.accentSoft, in: Capsule())
            }
            Spacer(minLength: 0)
            Text(ResultsView.timeFormatter.string(from: result.updatedAt))
                .font(.system(size: 10.5))
                .foregroundStyle(FitRoomTheme.secondary)
        }
        .frame(height: 24)
    }

    private var canvas: some View {
        GeometryReader { geometry in
            ZStack {
                Color.white
                if let currentImage {
                    Image(uiImage: currentImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                        .offset(x: dragOffset * 0.28)
                        .accessibilityIdentifier("resultDetailImage")
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "photo")
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(FitRoomTheme.secondary)
                        Text(TryOnFailureText.resultUnavailable)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(FitRoomTheme.secondary)
                    }
                    .accessibilityIdentifier("resultDetailMissing")
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Rectangle())
            .gesture(swipe)
        }
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(FitRoomTheme.ink.opacity(0.06))
        )
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                dragOffset = value.translation.width
            }
            .onEnded { value in
                let dx = value.translation.width
                dragOffset = 0
                guard dx < -34 || dx > 34 else { return }
                let target = dx < 0 ? angle.next : angle.previous
                // 只切到有图的方位，避免滑出一片空白
                if case .partial(let angles) = completeness, !angles.contains(target) { return }
                withAnimation(.easeInOut(duration: 0.16)) { angle = target }
            }
    }

    private var angleBar: some View {
        HStack(spacing: 6) {
            ForEach(TryOn2DViewAngle.allCases) { item in
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) { angle = item }
                } label: {
                    Text(item.shortTitle)
                        .font(.system(size: 10, weight: item == angle ? .semibold : .regular))
                        .foregroundStyle(item == angle ? .white : FitRoomTheme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(item == angle ? FitRoomTheme.accent : FitRoomTheme.surface, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!hasImage(item))
                .opacity(hasImage(item) ? 1 : 0.35)
            }
        }
        .frame(height: 30)
    }

    private func hasImage(_ item: TryOn2DViewAngle) -> Bool {
        switch completeness {
        case .complete: true
        case .partial(let angles): angles.contains(item)
        case .missing: false
        }
    }

    @ViewBuilder
    private var noticeRow: some View {
        if case .partial = completeness {
            notice(TryOnFailureText.resultIncomplete)
        } else if missingAssets > 0, !result.isLegacy {
            notice(TryOnFailureText.garmentMissing)
        } else if result.isLegacy {
            notice(TryOnFailureText.legacyNoGarments)
        }
    }

    private func notice(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 10))
            Text(text)
                .font(.system(size: 10.5, weight: .medium))
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .foregroundStyle(FitRoomTheme.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(FitRoomTheme.surface, in: Capsule())
    }

    private var actionList: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                actionButton("存这张到相册", systemImage: "square.and.arrow.down", enabled: currentImage != nil) {
                    guard let currentImage else { return }
                    UIImageWriteToSavedPhotosAlbum(currentImage, nil, nil, nil)
                    savedNotice = "已把当前方位写入相册「最近项目」。"
                }
                .accessibilityIdentifier("resultSaveToAlbum")

                if let currentImage {
                    ShareLink(item: Image(uiImage: currentImage), preview: SharePreview(result.title, image: Image(uiImage: currentImage))) {
                        actionLabel("分享这张", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("resultShare")
                } else {
                    actionLabel("分享这张", systemImage: "square.and.arrow.up")
                        .opacity(0.4)
                }
            }

            actionButton("回试穿继续改", systemImage: "slider.horizontal.3", enabled: !result.isLegacy && missingAssets == 0 && hasAnyImage) {
                onOpenInTryOn()
            }
            .accessibilityIdentifier("resultOpenInTryOn")

            actionButton("删除", systemImage: "trash", enabled: true, destructive: true) {
                confirmingDelete = true
            }
            .accessibilityIdentifier("resultDelete")
        }
        .padding(.bottom, 4)
    }

    private func actionButton(
        _ title: String,
        systemImage: String,
        enabled: Bool,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            actionLabel(title, systemImage: systemImage, destructive: destructive)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }

    private func actionLabel(_ title: String, systemImage: String, destructive: Bool = false) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            Spacer(minLength: 0)
        }
        .foregroundStyle(destructive ? FitRoomTheme.warning : FitRoomTheme.ink)
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
