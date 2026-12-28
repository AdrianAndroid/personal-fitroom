import SwiftUI

struct RootView: View {
    @Bindable var model: StudioViewModel
    /// 启动就落在 2D 试穿：这是主入口（3D 已归档；成品层已撤，成品只显示在试穿画布上）
    @State private var selectedTab = 0
    @State private var showingSettings = false

    var body: some View {
        TabView(selection: $selectedTab) {
            TryOn2DView(model: model, onOpenSettings: { showingSettings = true })
                .tabItem { Label("2D 试穿", systemImage: "square.grid.2x2.fill") }
                .tag(0)

            WardrobeView(model: model)
                .tabItem { Label("衣橱", systemImage: "tshirt.fill") }
                .tag(1)
        }
        .tint(FitRoomTheme.accent)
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
}
