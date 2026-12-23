import SwiftUI

struct OutfitsView: View {
    @Bindable var model: StudioViewModel
    let openStudio: () -> Void
    @State private var outfitToRename: Outfit?
    @State private var renameText = ""
    @State private var outfitToDelete: Outfit?

    var body: some View {
        NavigationStack {
            Group {
                if model.outfits.isEmpty {
                    ContentUnavailableView {
                        Label("还没有保存的搭配", systemImage: "square.stack.3d.up")
                    } description: {
                        Text("在试衣间调整人偶和衣服，然后点击“保存为搭配”。")
                    } actions: {
                        Button("去试衣间") { openStudio() }
                            .buttonStyle(.borderedProminent)
                            .tint(FitRoomTheme.accent)
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: 16) {
                            ForEach(model.sortedOutfits) { outfit in
                                outfitCard(outfit)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(FitRoomTheme.background)
            .navigationTitle("我的搭配")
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
                Text("删除后无法恢复，但不会删除人偶和衣橱中的衣服。")
            }
        }
    }

    private func outfitCard(_ outfit: Outfit) -> some View {
        Button {
            model.open(outfit)
            openStudio()
        } label: {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(FitRoomTheme.accentSoft)
                    Image(systemName: "figure.stand")
                        .font(.system(size: 40, weight: .ultraLight))
                        .foregroundStyle(FitRoomTheme.accent)
                }
                .frame(width: 92, height: 112)

                VStack(alignment: .leading, spacing: 7) {
                    Text(outfit.name)
                        .font(.headline)
                    Text(outfitSummary(outfit))
                        .font(.subheadline)
                        .foregroundStyle(FitRoomTheme.secondary)
                        .lineLimit(2)
                    Text(outfit.updatedAt, format: .dateTime.month().day().hour().minute())
                        .font(.caption)
                        .foregroundStyle(FitRoomTheme.secondary)
                    Text("点击打开搭配")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(FitRoomTheme.accent)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(FitRoomTheme.secondary)
            }
            .padding(12)
            .foregroundStyle(FitRoomTheme.ink)
            .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 22))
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
            Button {
                renameText = outfit.name
                outfitToRename = outfit
            } label: {
                Label("重命名", systemImage: "pencil")
            }
            .tint(FitRoomTheme.accent)
        }
    }

    private func outfitSummary(_ outfit: Outfit) -> String {
        GarmentSlot.allCases.compactMap { slot in
            guard let id = outfit.selections[slot]?.assetID,
                  let asset = GarmentCatalog.asset(id: id) else { return nil }
            return asset.name
        }.joined(separator: " · ")
    }
}
