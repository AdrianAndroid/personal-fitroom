import SwiftUI

struct RootView: View {
    @Bindable var model: StudioViewModel
    /// 启动就落在 2D 试穿：这是主入口
    @State private var selectedTab = 0
    @State private var showingSettings = false
    /// 生成中的全屏进度：由试穿页写入，这里盖住整屏（含 Tab 栏与顶栏）
    @State private var generation = GenerationCenter()

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                TryOn2DView(model: model, onOpenSettings: { showingSettings = true })
                    .tabItem { Label("2D 试穿", systemImage: "square.grid.2x2.fill") }
                    .tag(0)

                WardrobeView(model: model)
                    .tabItem { Label("衣橱", systemImage: "tshirt.fill") }
                    .tag(1)

                ResultsView(
                    model: model,
                    onOpenInTryOn: { result in
                        // 回试穿继续改：回填人像与各槽单品，切 Tab 0，不发请求
                        model.apply(result: result)
                        selectedTab = 0
                    },
                    onGoTryOn: { selectedTab = 0 }
                )
                .tabItem { Label("成品", systemImage: "photo.stack.fill") }
                .tag(2)
            }
            .tint(FitRoomTheme.accent)
            .environment(generation)

            if generation.isActive {
                generationOverlay
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: generation.isActive)
        .sheet(isPresented: $showingSettings) {
            SettingsView(model: model)
        }
        .alert("本地数据提示", isPresented: Binding(
            get: { model.storageWarning != nil },
            set: { if !$0 { model.storageWarning = nil } }
        )) {
            Button("知道了", role: .cancel) { model.storageWarning = nil }
        } message: {
            Text(model.storageWarning ?? "")
        }
    }

    /// 全屏遮罩：压暗背景 + 进度 + 组合标题 + 取消，盖住 Tab 栏
    private var generationOverlay: some View {
        ZStack {
            Color.black.opacity(0.30)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                ProgressView(value: max(0.02, min(1, generation.progress)))
                    .progressViewStyle(.linear)
                    .tint(FitRoomTheme.accent)
                    .frame(width: 214)

                Text("正在出图 \(Int(max(0.02, min(1, generation.progress)) * 100))%")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(FitRoomTheme.ink)

                Text(generation.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(FitRoomTheme.secondary)
                    .lineLimit(1)

                Button("取消") { generation.cancel() }
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(FitRoomTheme.accent)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 22)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
            .accessibilityIdentifier("tryOn2DGeneratingOverlay")
        }
        .accessibilityAddTraits(.isModal)
    }
}
