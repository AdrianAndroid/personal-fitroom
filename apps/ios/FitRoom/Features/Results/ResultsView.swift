import SwiftUI

/// 成品 Tab：按 `updatedAt` 倒序的网格，缩略图固定取正面。
///
/// 交互：
/// - 点开进详情；长按进入选择态，可多选批量删（无全选，只能逐个点）；
/// - 顶部显示「共 N 套 · 占用 X MB」，不设阈值、不提醒、不自动删。
struct ResultsView: View {
    @Bindable var model: StudioViewModel
    /// 详情里点「回试穿继续改」→ 回填并切到试穿 Tab
    var onOpenInTryOn: (SavedResult) -> Void
    /// 空态的「去试穿」
    var onGoTryOn: () -> Void = {}

    @State private var selecting = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var detail: SavedResult?
    @State private var confirmingBatchDelete = false
    @State private var batchNotice: String?

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(spacing: 10) {
            header
            content
            if selecting { batchBar }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(FitRoomTheme.background.ignoresSafeArea())
        .sheet(item: $detail) { result in
            ResultDetailView(model: model, result: result) {
                detail = nil
                onOpenInTryOn(result)
            }
        }
        .alert("删除 \(selectedIDs.count) 套成品？", isPresented: $confirmingBatchDelete) {
            Button("删除", role: .destructive) {
                let ids = Array(selectedIDs)
                let outcome = model.deleteResults(ids: ids)
                if outcome.failed > 0 {
                    batchNotice = "已删 \(outcome.deleted) 套，\(outcome.failed) 套删失败"
                }
                selecting = false
                selectedIDs = []
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只删这些成品和它们自己的图，不动衣橱素材。")
        }
        .alert("批量删除", isPresented: Binding(
            get: { batchNotice != nil },
            set: { if !$0 { batchNotice = nil } }
        )) {
            Button("知道了", role: .cancel) { batchNotice = nil }
        } message: {
            Text(batchNotice ?? "")
        }
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(spacing: 8) {
            if selecting {
                Button("取消") {
                    selecting = false
                    selectedIDs = []
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(FitRoomTheme.accent)
                .accessibilityIdentifier("resultsCancelSelection")
            }

            Text(selecting ? "已选 \(selectedIDs.count) 套" : "成品")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(FitRoomTheme.ink)

            Spacer(minLength: 8)

            Text("共 \(model.results.count) 套 · 占用 \(byteText(model.resultsBytes))")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(FitRoomTheme.secondary)
                .accessibilityIdentifier("resultsStats")
        }
        .frame(height: 34)
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        if model.results.isEmpty {
            emptyState
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(model.sortedResults) { result in
                        cell(result)
                    }
                }
                .padding(.bottom, 6)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "photo.stack")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(FitRoomTheme.secondary)
            Text("还没有成品")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(FitRoomTheme.ink)
            Text("去 2D 试穿选一套单品，出图后就会出现在这里")
                .font(.system(size: 11.5))
                .foregroundStyle(FitRoomTheme.secondary)
                .multilineTextAlignment(.center)
            Button("去试穿") { onGoTryOn() }
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 20)
                .padding(.vertical, 9)
                .background(FitRoomTheme.accent, in: Capsule())
                .foregroundStyle(.white)
                .accessibilityIdentifier("resultsGoTryOn")
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func cell(_ result: SavedResult) -> some View {
        let picked = selectedIDs.contains(result.id)
        return VStack(alignment: .leading, spacing: 6) {
            thumbnail(result)
                .overlay(alignment: .topLeading) {
                    if selecting {
                        Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(picked ? FitRoomTheme.accent : .white)
                            .padding(6)
                            .accessibilityIdentifier("resultsCheck-\(result.id.uuidString)")
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(picked ? FitRoomTheme.accent : FitRoomTheme.ink.opacity(0.06), lineWidth: picked ? 2 : 1)
                )

            Text(result.title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(FitRoomTheme.ink)
                .lineLimit(1)

            Text(Self.timeFormatter.string(from: result.updatedAt))
                .font(.system(size: 10))
                .foregroundStyle(FitRoomTheme.secondary)
        }
        .padding(7)
        .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        // 不能用 Button + simultaneousGesture(长按)：那样长按会连带触发一次 tap，
        // 把刚选上的那张立刻取消掉（现网实测「已选 0 套」就是这个）
        .onTapGesture {
            if selecting {
                if picked { selectedIDs.remove(result.id) } else { selectedIDs.insert(result.id) }
            } else {
                detail = result
            }
        }
        .onLongPressGesture(minimumDuration: 0.4) {
            guard !selecting else { return }
            selecting = true
            selectedIDs = [result.id]
        }
        .accessibilityIdentifier("resultCell-\(result.id.uuidString)")
        .accessibilityAddTraits(.isButton)
    }

    /// 缩略图固定取正面；正面缺失回退最近可用方位并给占位
    @ViewBuilder
    private func thumbnail(_ result: SavedResult) -> some View {
        let completeness = ResultStore.completeness(of: result.id)
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(FitRoomTheme.accentSoft.opacity(0.55))
            if let image = ResultStore.image(id: result.id, angle: .front) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .clipped()
            } else if case .partial(let angles) = completeness,
                      let fallback = angles.min(by: { abs($0.compassCell.row) < abs($1.compassCell.row) }),
                      let image = ResultStore.image(id: result.id, angle: fallback) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .clipped()
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(FitRoomTheme.secondary)
            }
        }
        .aspectRatio(2.0 / 3.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - 批量条

    private var batchBar: some View {
        HStack {
            Text(selectedIDs.isEmpty ? "长按缩略图开始选择" : "已选 \(selectedIDs.count) 套")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(FitRoomTheme.secondary)
            Spacer()
            Button {
                confirmingBatchDelete = true
            } label: {
                Text("删除 \(selectedIDs.count) 套")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(selectedIDs.isEmpty ? FitRoomTheme.secondary : .white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(selectedIDs.isEmpty ? Color.white : FitRoomTheme.warning, in: Capsule())
            }
            .disabled(selectedIDs.isEmpty)
            .accessibilityIdentifier("resultsBatchDelete")
        }
        .frame(height: 44)
    }

    static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter
    }()

    private func byteText(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useMB, .useKB]
        return formatter.string(fromByteCount: bytes)
    }
}
