import SwiftUI

struct RootView: View {
    @Bindable var model: StudioViewModel
    /// 启动落在「成品」：有成品直接显示，没有成品再点去试穿（3D 已归档，见 archive/3d-studio）
    @State private var selectedTab = 0
    @State private var showingSettings = false

    var body: some View {
        TabView(selection: $selectedTab) {
            ResultsView(model: model, selectedTab: $selectedTab) {
                showingSettings = true
            }
            .tabItem { Label("成品", systemImage: "sparkles.rectangle.stack") }
            .tag(0)

            TryOn2DView(
                model: model,
                onOpenSettings: { showingSettings = true },
                onGenerated: { selectedTab = 0 }
            )
            .tabItem { Label("2D 试穿", systemImage: "square.grid.2x2.fill") }
            .tag(1)

            WardrobeView(model: model)
                .tabItem { Label("衣橱", systemImage: "tshirt.fill") }
                .tag(2)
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
