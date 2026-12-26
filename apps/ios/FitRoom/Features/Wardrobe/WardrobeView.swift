import SwiftUI

struct WardrobeView: View {
    @Bindable var model: StudioViewModel
    @State private var selectedSlot: GarmentSlot?
    @State private var showingAddOptions = false

    private var filteredAssets: [GarmentAsset] {
        guard let selectedSlot else { return GarmentCatalog.all }
        return GarmentCatalog.assets(for: selectedSlot)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    filterBar
                    Text("所有衣服均为内置占位资产；2D 搭配用的是预生成成片，不是实时渲染。")
                        .font(.footnote)
                        .foregroundStyle(FitRoomTheme.secondary)
                        .padding(.horizontal, 16)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 14)], spacing: 16) {
                        ForEach(filteredAssets) { asset in
                            garmentCard(asset)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 12)
            }
            .background(FitRoomTheme.background)
            .navigationTitle("我的衣橱")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAddOptions = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("添加衣服")
                }
            }
            .confirmationDialog("添加衣服", isPresented: $showingAddOptions, titleVisibility: .visible) {
                Button("从内置服装选择") {}
                Button("拍照录入衣服（后续开放）") {}
                    .disabled(true)
                Button("取消", role: .cancel) {}
            } message: {
                Text("当前所有可穿衣服已内置。拍照录入衣服尚未实现。")
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterButton(title: "全部", slot: nil)
                ForEach(GarmentSlot.allCases) { slot in
                    filterButton(title: slot.displayName, slot: slot)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func filterButton(title: String, slot: GarmentSlot?) -> some View {
        let selected = selectedSlot == slot
        return Button {
            withAnimation { selectedSlot = slot }
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .foregroundStyle(selected ? FitRoomTheme.surface : FitRoomTheme.secondary)
                .background(selected ? FitRoomTheme.accent : FitRoomTheme.surface, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func garmentCard(_ asset: GarmentAsset) -> some View {
        let isWearing = model.selection(for: asset.slot)?.assetID == asset.id
        return Button {
            model.select(asset)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(FitRoomTheme.surface)
                        .frame(height: 145)
                    Image(systemName: asset.slot.symbolName)
                        .font(.system(size: 48, weight: .ultraLight))
                        .foregroundStyle(FitRoomTheme.accent)
                    Text("已入库")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(FitRoomTheme.accentSoft, in: Capsule())
                        .padding(10)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(asset.name)
                        .font(.subheadline.weight(.semibold))
                    Text(asset.detail)
                        .font(.caption)
                        .foregroundStyle(FitRoomTheme.secondary)
                    Text(isWearing ? "当前穿着" : "点击穿上")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(isWearing ? FitRoomTheme.accent : FitRoomTheme.secondary)
                        .padding(.top, 3)
                }
                .padding(12)
            }
            .foregroundStyle(FitRoomTheme.ink)
            .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay {
                if isWearing {
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(FitRoomTheme.accent, lineWidth: 2)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
