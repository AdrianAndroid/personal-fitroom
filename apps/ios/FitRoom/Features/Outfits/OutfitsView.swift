import SwiftUI

/// 搭配：一个 Tab 管两种状态——「我的搭配」（可继续编辑的配方，封面用真实整图）和
/// 「成片」（已经定稿的图，可放大、存相册、分享、删除）。
struct OutfitsView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case outfits
        case shots

        var id: String { rawValue }

        var title: String {
            switch self {
            case .outfits: "我的搭配"
            case .shots: "成片"
            }
        }
    }

    @Bindable var model: StudioViewModel
    @Binding var selectedTab: Int
    /// 由 RootView 持有：设置页点「我的搭配 / 我的成片」要能直接落到对应分段
    @Binding var mode: Mode
    @State private var outfitToRename: Outfit?
    @State private var renameText = ""
    @State private var outfitToDelete: Outfit?
    @State private var previewShot: Shot?
    @State private var previewLook: OutfitLook?
    @State private var previewMine: WardrobeItem?
    @State private var actionNotice: String?

    private var sampleLooks: [OutfitLook] { OutfitLookLibrary.all() }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("视图", selection: $mode) {
                    ForEach(Mode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 10)

                switch mode {
                case .outfits: outfitList
                case .shots: shotList
                }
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
            .sheet(item: $previewShot) { shot in
                ShotDetailView(shot: shot) { model.deleteShot(shot) }
            }
            .sheet(item: $previewMine) { look in
                MyLookDetailView(look: look)
            }
            .sheet(item: $previewLook) { look in
                SampleLookView(look: look)
            }
            .alert("提示", isPresented: Binding(
                get: { actionNotice != nil },
                set: { if !$0 { actionNotice = nil } }
            )) {
                Button("知道了", role: .cancel) { actionNotice = nil }
            } message: {
                Text(actionNotice ?? "")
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
            open(outfit)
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
                makeShot(outfit)
            } label: {
                Label("存成片", systemImage: "photo.badge.plus")
            }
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
            Button { makeShot(outfit) } label: {
                Label("成片", systemImage: "photo.badge.plus")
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

    // MARK: - 成片

    @ViewBuilder
    private var shotList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !myLooks.isEmpty {
                    sectionTitle("我的造型（\(myLooks.count)）", hint: "自己导入的整套效果图，可以逐方位翻看、存相册")
                    LazyVGrid(columns: shotColumns, spacing: 14) {
                        ForEach(myLooks) { look in
                            Button { previewMine = look } label: {
                                myLookCard(look)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if !model.sortedShots.isEmpty {
                    sectionTitle("我的成片（\(model.shots.count)）", hint: "在「我的搭配」里长按或左滑可以存成片")
                    LazyVGrid(columns: shotColumns, spacing: 14) {
                        ForEach(model.sortedShots) { shot in
                            Button { previewShot = shot } label: {
                                shotCard(shot)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                sectionTitle(
                    "示例成片（\(sampleLooks.count)）",
                    hint: model.sortedShots.isEmpty ? "随包内置，用来对效果；你自己的成片会排在它上面" : "随包内置的美图换装样例"
                )
                LazyVGrid(columns: shotColumns, spacing: 14) {
                    ForEach(sampleLooks) { look in
                        Button { previewLook = look } label: {
                            sampleCard(look)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
            .padding(.top, 4)
        }
    }

    private var myLooks: [WardrobeItem] {
        ItemRepository.shared.looks().filter { $0.source == .user }
    }

    private func myLookCard(_ look: WardrobeItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(FitRoomTheme.surface)
                if let image = myLookImage(look, angle: .front) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "square.stack.3d.up.slash")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(FitRoomTheme.secondary)
                }
            }
            .frame(height: 168)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            Text(look.name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(FitRoomTheme.ink)
                .lineLimit(1)
            Text("我的造型 · \(look.views.count) 个方位")
                .font(.system(size: 10))
                .foregroundStyle(FitRoomTheme.secondary)
        }
        .accessibilityIdentifier("myLookCard")
    }

    private func myLookImage(_ look: WardrobeItem, angle: TryOn2DViewAngle) -> UIImage? {
        guard let hit = ItemRepository.shared.imageURL(for: look, angle: angle) else { return nil }
        return UIImage(contentsOfFile: hit.url.path)
    }

    private var shotColumns: [GridItem] {
        [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
    }

    private func sectionTitle(_ title: String, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(FitRoomTheme.ink)
            Text(hint)
                .font(.system(size: 10.5))
                .foregroundStyle(FitRoomTheme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }

    private func shotCard(_ shot: Shot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(FitRoomTheme.surface)
                if let image = TryOn2DLibrary.image(folder: shot.folder, angle: angle(of: shot)) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            Text(shot.name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(FitRoomTheme.ink)
                .lineLimit(1)
            Text(shot.createdAt, format: .dateTime.month().day().hour().minute())
                .font(.system(size: 10))
                .foregroundStyle(FitRoomTheme.secondary)
        }
    }

    private func sampleCard(_ look: OutfitLook) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(FitRoomTheme.surface)
                if let image = OutfitLookImages.image(look.image) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(FitRoomTheme.secondary)
                }
            }
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            Text(look.name)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(FitRoomTheme.ink)
                .lineLimit(1)
            Text(look.subtitle)
                .font(.system(size: 10))
                .foregroundStyle(FitRoomTheme.secondary)
                .lineLimit(1)
        }
    }

    private func angle(of shot: Shot) -> TryOn2DViewAngle {
        TryOn2DViewAngle(rawValue: shot.angle) ?? .front
    }

    // MARK: - 动作

    /// 打开搭配：写回 model 当前搭配，然后切到试穿页继续改
    private func open(_ outfit: Outfit) {
        model.open(outfit)
        selectedTab = 0
    }

    private func makeShot(_ outfit: Outfit) {
        guard let folder = folderName(of: outfit) else {
            actionNotice = "这套搭配还没有对应成片，先在试穿页看一眼再存。"
            return
        }
        model.addShot(name: outfit.name, folder: folder, angle: .front)
        withAnimation { mode = .shots }
    }
}

/// 单条成片：大图 + 存相册 / 分享 / 删除
private struct ShotDetailView: View {
    let shot: Shot
    var onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var notice: String?

    private var image: UIImage? {
        TryOn2DLibrary.image(folder: shot.folder, angle: TryOn2DViewAngle(rawValue: shot.angle) ?? .front)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    } else {
                        Text("这张成片的图不在包里了")
                            .font(.footnote)
                            .foregroundStyle(FitRoomTheme.secondary)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(shot.name)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(FitRoomTheme.ink)
                        Text("\(shot.folder) · \(shot.angle)")
                            .font(.caption)
                            .foregroundStyle(FitRoomTheme.secondary)
                        Text(shot.createdAt, format: .dateTime.year().month().day().hour().minute())
                            .font(.caption)
                            .foregroundStyle(FitRoomTheme.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 10) {
                        Button {
                            if let image {
                                UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                                notice = "已写入相册「最近项目」。"
                            }
                        } label: {
                            Label("存相册", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        if let image {
                            ShareLink(item: Image(uiImage: image), preview: SharePreview(shot.name, image: Image(uiImage: image))) {
                                Label("分享", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
                .padding(20)
            }
            .background(FitRoomTheme.background)
            .navigationTitle("成片")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        onDelete()
                        dismiss()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel("删除成片")
                }
            }
            .alert("已保存", isPresented: Binding(
                get: { notice != nil },
                set: { if !$0 { notice = nil } }
            )) {
                Button("好", role: .cancel) { notice = nil }
            } message: {
                Text(notice ?? "")
            }
        }
    }
}

/// 内置示例成片的详情
private struct SampleLookView: View {
    let look: OutfitLook
    @Environment(\.dismiss) private var dismiss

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

                    VStack(alignment: .leading, spacing: 8) {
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
                }
                .padding(20)
            }
            .background(FitRoomTheme.background)
            .navigationTitle("示例成片")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
