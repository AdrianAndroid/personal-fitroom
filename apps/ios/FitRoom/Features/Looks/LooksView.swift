import SwiftUI

/// 成片：AI 换装生成的 2D 搭配图，离线随包发布，点开可放大、存相册、分享。
struct LooksView: View {
    private let looks = OutfitLookLibrary.all()
    @State private var selected: OutfitLook?
    @Environment(\.displayScale) private var displayScale

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    }

    var body: some View {
        NavigationStack {
            Group {
                if looks.isEmpty {
                    ContentUnavailableView {
                        Label("还没有成片", systemImage: "photo.stack")
                    } description: {
                        Text("成片是用 AI 换装把真实单品穿到你的人偶上生成的 2D 搭配图。")
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(looks) { look in
                                Button { selected = look } label: {
                                    card(look)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(look.name)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(FitRoomTheme.background)
            .navigationTitle("成片")
            .sheet(item: $selected) { look in
                LookDetailView(look: look)
            }
        }
    }

    private func card(_ look: OutfitLook) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(FitRoomTheme.surface)
                if let image = OutfitLookImages.image(look.image) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(FitRoomTheme.secondary)
                }
            }
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            Text(look.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FitRoomTheme.ink)
                .lineLimit(1)
            Text(look.subtitle)
                .font(.caption2)
                .foregroundStyle(FitRoomTheme.secondary)
                .lineLimit(1)
        }
    }
}

private struct LookDetailView: View {
    let look: OutfitLook
    @Environment(\.dismiss) private var dismiss
    @State private var savedNotice: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let image = OutfitLookImages.image(look.image) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text(look.name)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(FitRoomTheme.ink)
                        Text(look.subtitle)
                            .font(.footnote)
                            .foregroundStyle(FitRoomTheme.secondary)

                        if !look.garments.isEmpty {
                            Text("单品：" + look.garmentNames.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(FitRoomTheme.secondary)
                        }
                        Text("生成方式：\(look.engine)（\(look.cost)）")
                            .font(.caption2)
                            .foregroundStyle(FitRoomTheme.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 12) {
                        Button {
                            save()
                        } label: {
                            Label("保存到相册", systemImage: "square.and.arrow.down")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .foregroundStyle(FitRoomTheme.surface)
                                .background(FitRoomTheme.ink, in: RoundedRectangle(cornerRadius: 15))
                        }
                        .buttonStyle(.plain)

                        if let image = OutfitLookImages.image(look.image) {
                            ShareLink(item: Image(uiImage: image), preview: SharePreview(look.name, image: Image(uiImage: image))) {
                                Label("分享", systemImage: "square.and.arrow.up")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.vertical, 12)
                                    .padding(.horizontal, 18)
                                    .foregroundStyle(FitRoomTheme.ink)
                                    .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 15))
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(FitRoomTheme.background)
            .navigationTitle("搭配成片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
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
    }

    private func save() {
        guard let image = OutfitLookImages.image(look.image) else {
            savedNotice = "图片读取失败，无法保存。"
            return
        }
        UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
        savedNotice = "已写入相册「最近项目」。"
    }
}
