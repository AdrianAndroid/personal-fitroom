import SwiftUI
import UIKit

/// 成品：首屏直接显示最近一次服务返回的成品（8 方位可切），持久保存在
/// `Application Support/FitRoom/Results/`，重启仍在。
/// 没有成品时给「去试穿」入口；已有成品时点「强制更新」重新向服务请求覆盖。
struct ResultsView: View {
    @Bindable var model: StudioViewModel
    @Binding var selectedTab: Int
    var onOpenSettings: () -> Void = {}

    @State private var selectedResultID: UUID?
    @State private var angle: TryOn2DViewAngle = .front
    @State private var phase: Phase = .idle
    /// 强制更新写盘后 +1，触发画布重读磁盘
    @State private var version = 0

    enum Phase: Equatable {
        case idle
        case updating(Double)
        case failed(String)
    }

    private var sortedResults: [SavedResult] { model.sortedResults }

    private var currentResult: SavedResult? {
        if let selectedResultID, let hit = sortedResults.first(where: { $0.id == selectedResultID }) {
            return hit
        }
        return sortedResults.first
    }

    private var isUpdating: Bool {
        if case .updating = phase { return true }
        return false
    }

    private var image: UIImage? {
        _ = version
        guard let currentResult, TryOn2DCache.hasResultSet(currentResult.id) else { return nil }
        return TryOn2DCache.resultImage(currentResult.id, angle: angle)
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            canvasCard
            angleBar
            if sortedResults.count > 1 {
                historyStrip
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(FitRoomTheme.background.ignoresSafeArea())
        .alert("更新失败", isPresented: Binding(
            get: {
                if case .failed = phase { return true }
                return false
            },
            set: { if !$0 { phase = .idle } }
        )) {
            Button("好", role: .cancel) { phase = .idle }
        } message: {
            if case .failed(let message) = phase { Text(message) }
        }
    }

    // MARK: - 顶部状态

    private var header: some View {
        HStack(spacing: 8) {
            Text("成品")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(FitRoomTheme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(FitRoomTheme.surface, in: Capsule())
                .accessibilityIdentifier("resultsTitle")

            if let currentResult {
                Text(currentResult.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(FitRoomTheme.ink)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(FitRoomTheme.surface, in: Capsule())
                    .accessibilityIdentifier("resultsCurrentTitle")
            }

            Spacer(minLength: 8)

            if let currentResult {
                Button {
                    forceUpdate(currentResult)
                } label: {
                    badge("arrow.clockwise")
                }
                .buttonStyle(.plain)
                .disabled(isUpdating)
                .accessibilityIdentifier("resultForceUpdate")
                .accessibilityLabel("强制更新这套成品")

                Button {
                    saveToPhotos()
                } label: {
                    badge("square.and.arrow.down")
                }
                .buttonStyle(.plain)
                .disabled(image == nil)
                .accessibilityIdentifier("resultSaveToPhotos")
                .accessibilityLabel("保存当前成品到相册")

                if let image {
                    ShareLink(item: Image(uiImage: image), preview: SharePreview(currentResult.title, image: Image(uiImage: image))) {
                        badge("square.and.arrow.up")
                    }
                    .accessibilityLabel("分享这套成品")
                }

                Menu {
                    Button {
                        goTryOn(currentResult)
                    } label: {
                        Label("回到试穿继续改", systemImage: "arrow.uturn.left")
                    }
                    Button(role: .destructive) {
                        delete(currentResult)
                    } label: {
                        Label("删除这套成品", systemImage: "trash")
                    }
                } label: {
                    badge("ellipsis")
                }
                .accessibilityIdentifier("resultMore")
            }

            Button {
                onOpenSettings()
            } label: {
                badge("gearshape.fill")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("resultOpenSettings")
            .accessibilityLabel("设置")
        }
        .frame(height: 34)
    }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(FitRoomTheme.ink)
            .frame(width: 34, height: 34)
            .background(FitRoomTheme.surface, in: Circle())
            .overlay(Circle().stroke(FitRoomTheme.ink.opacity(0.08)))
    }

    // MARK: - 画布

    private var canvasCard: some View {
        GeometryReader { geometry in
            ZStack {
                Color.white
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        // 按原比例完整显示整张人像，不裁头脚
                        .scaledToFit()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .accessibilityIdentifier("resultImage")
                } else {
                    placeholder
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(FitRoomTheme.ink.opacity(0.06))
            )
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        switch phase {
        case .updating(let value):
            VStack(spacing: 10) {
                ProgressView(value: max(0.02, min(1, value)))
                    .progressViewStyle(.linear)
                    .tint(FitRoomTheme.accent)
                    .frame(width: 150)
                Text("正在强制更新 \(Int(max(0.02, value) * 100))%")
                    .font(.footnote.weight(.medium))
                    .accessibilityIdentifier("resultUpdating")
                Button("取消") { TryOn2DService.shared.cancel(); phase = .idle }
                    .font(.footnote)
            }
            .foregroundStyle(FitRoomTheme.secondary)

        case .failed:
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 26, weight: .light))
                Text("这套成品的图暂时读不到，点强制更新重试")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("resultMissing")
            }
            .foregroundStyle(FitRoomTheme.secondary)

        case .idle:
            VStack(spacing: 12) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(FitRoomTheme.accent)
                Text("还没有成品")
                    .font(.headline)
                    .foregroundStyle(FitRoomTheme.ink)
                    .accessibilityIdentifier("resultEmpty")
                Text("先去试穿生成一次，服务返回的 8 张图会保存在这里，下次打开直接显示。")
                    .font(.footnote)
                    .foregroundStyle(FitRoomTheme.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                Button {
                    selectedTab = 1
                } label: {
                    Text("去试穿")
                        .font(.system(size: 13.5, weight: .semibold))
                        .padding(.horizontal, 22)
                        .padding(.vertical, 9)
                        .background(FitRoomTheme.accent, in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("resultGoTryOn")
            }
        }
    }

    // MARK: - 8 方位

    private var angleBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(TryOn2DViewAngle.allCases, id: \.self) { item in
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { angle = item }
                    } label: {
                        Text(item.shortTitle)
                            .font(.system(size: 11.5, weight: angle == item ? .semibold : .regular))
                            .foregroundStyle(angle == item ? .white : FitRoomTheme.ink)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(
                                angle == item ? FitRoomTheme.accent : FitRoomTheme.surface,
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("resultAngle-\(item.fileName)")
                }
            }
        }
        .frame(height: 40)
    }

    // MARK: - 历史成品

    private var historyStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(sortedResults) { result in
                    Button {
                        selectedResultID = result.id
                        angle = .front
                        phase = .idle
                    } label: {
                        VStack(spacing: 4) {
                            Group {
                                if let thumb = TryOn2DCache.resultImage(result.id, angle: .front) {
                                    Image(uiImage: thumb).resizable().scaledToFit()
                                } else {
                                    ZStack {
                                        FitRoomTheme.accentSoft
                                        Image(systemName: "figure.stand")
                                            .foregroundStyle(FitRoomTheme.accent)
                                    }
                                }
                            }
                            .frame(width: 54, height: 68)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(
                                        result.id == currentResult?.id ? FitRoomTheme.accent : FitRoomTheme.ink.opacity(0.06),
                                        lineWidth: result.id == currentResult?.id ? 2 : 1
                                    )
                            )
                            Text(result.title)
                                .font(.system(size: 9.5))
                                .foregroundStyle(FitRoomTheme.secondary)
                                .lineLimit(1)
                                .frame(width: 54)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("resultThumb-\(result.id.uuidString)")
                }
            }
            .padding(.vertical, 4)
        }
        .frame(height: 96)
    }

    // MARK: - 动作

    /// 强制更新：用保存的人像 + 单品重新向服务请求，成功后覆写这套成品的 8 张图
    private func forceUpdate(_ result: SavedResult) {
        guard let avatar = ItemRepository.shared.item(id: result.avatarID) else {
            phase = .failed("原来的人像已经删掉了，无法强制更新")
            return
        }
        let garments = result.garmentIDs.compactMap { ItemRepository.shared.item(id: $0) }
        guard garments.count >= 3 else {
            phase = .failed("原来搭配的单品已经删掉了，无法强制更新")
            return
        }
        phase = .updating(0.02)
        Task {
            do {
                let generated = try await TryOn2DService.shared.generate(
                    avatar: avatar,
                    garments: garments,
                    baseURL: model.settings.serviceBaseURLRaw
                ) { value in
                    Task { @MainActor in
                        if case .updating = phase { phase = .updating(value) }
                    }
                }
                for (angle, image) in generated.images {
                    if let data = image.jpegData(compressionQuality: 0.92) {
                        TryOn2DCache.storeResult(result.id, angle: angle, data: data)
                    }
                }
                model.touchResult(result.id)
                version += 1
                phase = .idle
                selectedResultID = result.id
                angle = .front
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func goTryOn(_ result: SavedResult) {
        if let avatar = ItemRepository.shared.item(id: result.avatarID) {
            model.setAvatar(avatar)
        }
        let order: [GarmentSlot] = [.top, .bottom, .shoes, .bag, .eyewear]
        for (index, id) in result.garmentIDs.enumerated() where index < order.count {
            if let asset = GarmentCatalog.asset(id: id) {
                model.select(asset)
            }
        }
        selectedTab = 1
    }

    private func saveToPhotos() {
        guard let image else { return }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
    }

    private func delete(_ result: SavedResult) {
        model.deleteResult(result.id)
        if selectedResultID == result.id { selectedResultID = nil }
        angle = .front
        phase = .idle
        version += 1
    }
}
