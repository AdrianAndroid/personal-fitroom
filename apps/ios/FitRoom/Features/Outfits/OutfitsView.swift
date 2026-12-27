import SwiftUI

/// 搭配：只有「我的搭配」——可继续编辑的配方，封面用真实整图。
/// 成片那一层已按产品定位撤掉（App 主线是散装单品 + 搭配），数据和模型一并移除。
struct OutfitsView: View {
    @Bindable var model: StudioViewModel
    @Binding var selectedTab: Int
    @State private var outfitToRename: Outfit?
    @State private var renameText = ""
    @State private var outfitToDelete: Outfit?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                outfitList
            }
            .background(FitRoomTheme.background)
            .navigationTitle("搭配")
            .alert("重命名搭配", isPresented: Binding(
                get: { outfitToRename != nil },
                set: { if !$0 { outfitToRename = nil } }
            )) {
                TextField("搭配名称", text: $renameText)
                Button("取消", role: .cancel) { outfitToRename = nil }
                Button("保存") {
                    if let outfitToRename {
                        model.rename(outfitToRename, to: renameText)
                    }
                    outfitToRename = nil
                }
            }
            .confirmationDialog("删除这套搭配？", isPresented: Binding(
                get: { outfitToDelete != nil },
                set: { if !$0 { outfitToDelete = nil } }
            ), titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    if let outfitToDelete { model.delete(outfitToDelete) }
                    outfitToDelete = nil
                }
                Button("取消", role: .cancel) { outfitToDelete = nil }
            } message: {
                Text("删除后无法恢复，但不会删除衣橱里的衣服。")
            }
        }
    }

    // MARK: - 我的搭配

    @ViewBuilder
    private var outfitList: some View {
        if model.outfits.isEmpty {
            ContentUnavailableView {
                Label("还没有保存的搭配", systemImage: "square.stack.3d.up")
            } description: {
                Text("在「2D 试穿」里挑好衣服，点顶部的存为搭配按钮就会出现在这里。")
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(model.sortedOutfits) { outfit in
                        outfitCard(outfit)
                    }
                }
                .padding(16)
            }
        }
    }

    private func outfitCard(_ outfit: Outfit) -> some View {
        let isCurrent = model.currentOutfitID == outfit.id
        return Button {
            resume(outfit)
        } label: {
            HStack(spacing: 14) {
                cover(outfit)
                    .frame(width: 84, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(FitRoomTheme.ink.opacity(0.06))
                    )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(outfit.name)
                            .font(.headline)
                            .foregroundStyle(FitRoomTheme.ink)
                            .lineLimit(1)
                        if isCurrent {
                            Text("当前")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(FitRoomTheme.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(FitRoomTheme.accentSoft, in: Capsule())
                        }
                    }
                    Text(outfitSummary(outfit))
                        .font(.subheadline)
                        .foregroundStyle(FitRoomTheme.secondary)
                        .lineLimit(2)
                    Text(outfit.updatedAt, format: .dateTime.month().day().hour().minute())
                        .font(.caption)
                        .foregroundStyle(FitRoomTheme.secondary)
                    Text("点击回到试穿继续改")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FitRoomTheme.accent)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(FitRoomTheme.secondary)
            }
            .padding(12)
            .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                renameText = outfit.name
                outfitToRename = outfit
            } label: {
                Label("重命名", systemImage: "pencil")
            }
            Button(role: .destructive) {
                outfitToDelete = outfit
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) { outfitToDelete = outfit } label: {
                Label("删除", systemImage: "trash")
            }
            Button { resume(outfit) } label: {
                Label("回到试穿", systemImage: "arrow.uturn.left")
            }
            .tint(FitRoomTheme.accent)
        }
    }

    @ViewBuilder
    private func cover(_ outfit: Outfit) -> some View {
        if let folder = folderName(of: outfit),
           let image = TryOn2DLibrary.image(folder: folder, angle: .front) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                FitRoomTheme.accentSoft
                Image(systemName: "figure.stand")
                    .font(.system(size: 28, weight: .ultraLight))
                    .foregroundStyle(FitRoomTheme.accent)
            }
        }
    }

    private func folderName(of outfit: Outfit) -> String? {
        // 外套按上装维度参与组合
        let top = outfit.selections[.outerwear]?.assetID ?? outfit.selections[.top]?.assetID
        guard let top,
              let bottom = outfit.selections[.bottom]?.assetID,
              let shoes = outfit.selections[.shoes]?.assetID else { return nil }
        return TryOn2DLibrary.resolve(
            top: top,
            bottom: bottom,
            shoes: shoes,
            bag: outfit.selections[.bag]?.assetID,
            eyewear: outfit.selections[.eyewear]?.assetID
        ).folder
    }

    private func outfitSummary(_ outfit: Outfit) -> String {
        let order: [GarmentSlot] = [.top, .outerwear, .bottom, .shoes, .bag, .eyewear]
        return order.compactMap { slot in
            guard let id = outfit.selections[slot]?.assetID,
                  let asset = GarmentCatalog.asset(id: id) else { return nil }
            return asset.name
        }.joined(separator: " · ")
    }

    // MARK: - 动作

    /// 打开搭配：写回 model 当前搭配，然后切到试穿页继续改
    private func resume(_ outfit: Outfit) {
        model.open(outfit)
        selectedTab = 0
    }
}
