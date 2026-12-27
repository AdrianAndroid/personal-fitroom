import SwiftUI

/// 设置：偏好 + 数据管家 + 关于。
///
/// 三个阶段的口径：本版只做「读一个 AppSettings + 清点本地数据 + 报版本」，
/// 批量导出相册和清空本地数据涉及系统权限与破坏性操作，留给下一版单独做。
struct SettingsView: View {
    @Bindable var model: StudioViewModel
    /// 点「我的搭配」→ 收起设置、切到搭配 Tab
    let onOpenOutfits: () -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var libraryVersion = 0
    @State private var reimportNotice: String?

    private var stats: TryOn2DLibrary.BundleStats { TryOn2DLibrary.bundleStats }
    private var repoStats: ItemRepository.Stats { ItemRepository.shared.stats }

    /// 我的库：衣服几件、人像几个（示例素材也在里面，它们就是首启代填的一次录入）
    private var myLibrarySummary: String {
        let garments = repoStats.garments
        let avatars = repoStats.avatars
        if garments == 0 && avatars == 0 { return "空的" }
        return "衣服 \(garments) 件 · 人像 \(avatars) 个"
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    browseSection
                    mineSection
                    aboutSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
            .background(FitRoomTheme.background.ignoresSafeArea())
            .alert("示例素材", isPresented: Binding(
                get: { reimportNotice != nil },
                set: { if !$0 { reimportNotice = nil } }
            )) {
                Button("好", role: .cancel) { reimportNotice = nil }
            } message: {
                Text(reimportNotice ?? "")
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .font(.system(size: 14, weight: .semibold))
                }
            }
        }
    }

    // MARK: - 浏览与出图

    private var browseSection: some View {
        card("浏览与出图") {
            toggleRow(
                title: "只看能直接出图的搭配",
                subtitle: "打开后选择器只列这套搭配下有实拍的单品；关掉就是全部单品随便搭。",
                isOn: Binding(
                    get: { model.settings.onlyCompatibleByDefault },
                    set: { model.setOnlyCompatibleByDefault($0) }
                ),
                identifier: "settingsOnlyCompatible"
            )

            divider

            toggleRow(
                title: "显示替身提示",
                subtitle: "当前组合没有实拍时，图上标出哪部分是借用最接近的那套。",
                isOn: Binding(
                    get: { model.settings.showStandInHints },
                    set: { model.setShowStandInHints($0) }
                ),
                identifier: "settingsStandInHints"
            )

            divider

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("打开的默认视角")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(FitRoomTheme.ink)
                    Text("每次进 2D 试穿先停在这个方位。")
                        .font(.system(size: 11))
                        .foregroundStyle(FitRoomTheme.secondary)
                }
                Spacer(minLength: 8)
                Picker("默认视角", selection: Binding(
                    get: { model.settings.defaultAngle },
                    set: { model.setDefaultAngle($0) }
                )) {
                    ForEach(TryOn2DViewAngle.allCases) { angle in
                        Text(angle.title).tag(angle)
                    }
                }
                .pickerStyle(.menu)
                .tint(FitRoomTheme.ink)
                .accessibilityIdentifier("settingsDefaultAngle")
            }
            .padding(.vertical, 10)

            divider

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("当前人像")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(FitRoomTheme.ink)
                    Text("试穿时用谁的体型与样子。缺方位会自动退到最接近的一面。")
                        .font(.system(size: 11))
                        .foregroundStyle(FitRoomTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Picker("当前人像", selection: Binding(
                    get: { model.selectedAvatar?.id ?? "seed:avatar_default" },
                    set: { id in
                        if let item = ItemRepository.shared.item(id: id) { model.setAvatar(item) }
                    }
                )) {
                    ForEach(ItemRepository.shared.avatars()) { avatar in
                        Text(avatar.source == .seed ? avatar.name : "我 · \(avatar.name)").tag(avatar.id)
                    }
                }
                .pickerStyle(.menu)
                .tint(FitRoomTheme.ink)
                .accessibilityIdentifier("settingsAvatar")
            }
            .padding(.vertical, 10)
        }
    }

    // MARK: - 我的东西

    private var mineSection: some View {
        card("我的东西") {
            linkRow(
                title: "我的搭配",
                value: "\(model.outfits.count) 套",
                identifier: "settingsOutfitsCount"
            ) {
                onOpenOutfits()
            }

            divider

            linkRow(
                title: "重新导入示例素材",
                value: "\(repoStats.seeded ? "补缺" : "未播种")",
                identifier: "settingsReimportSeeds"
            ) {
                let added = SeedBootstrap.reimport()
                reimportNotice = added > 0 ? "已补回 \(added) 件示例素材" : "示例素材都在，没缺"
                libraryVersion += 1
                NotificationCenter.default.post(name: .fitRoomLibraryChanged, object: nil)
            }

            divider

            Text("批量导出相册、清空本地数据在下一版接上。")
                .font(.system(size: 11))
                .foregroundStyle(FitRoomTheme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
        }
    }

    // MARK: - 关于

    private var aboutSection: some View {
        card("关于") {
            infoRow(title: "素材包", value: "\(stats.images) 张 · \(stats.folders) 组（随 App，可删）")
            divider
            infoRow(title: "我的库", value: myLibrarySummary)
            divider
            infoRow(title: "配件基座", value: TryOn2DLibrary.baseComboTitle)
            divider
            infoRow(title: "版本", value: appVersion)
            divider
            infoRow(title: "数据", value: "全部离线，不出设备")
        }
    }

    // MARK: - 组件

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(FitRoomTheme.secondary)
                .padding(.horizontal, 4)
                .padding(.bottom, 6)

            VStack(spacing: 0) {
                content()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(FitRoomTheme.ink.opacity(0.06))
            )
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(FitRoomTheme.ink.opacity(0.06))
            .frame(height: 1)
    }

    private func toggleRow(
        title: String,
        subtitle: String,
        isOn: Binding<Bool>,
        identifier: String
    ) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(FitRoomTheme.ink)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(FitRoomTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.switch)
        .tint(FitRoomTheme.accent)
        .padding(.vertical, 10)
        .accessibilityIdentifier(identifier)
    }

    private func linkRow(
        title: String,
        value: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(FitRoomTheme.ink)
                Spacer(minLength: 8)
                Text(value)
                    .font(.system(size: 12))
                    .foregroundStyle(FitRoomTheme.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(FitRoomTheme.secondary.opacity(0.7))
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func infoRow(title: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(title)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(FitRoomTheme.ink)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(FitRoomTheme.secondary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 11)
    }
}
