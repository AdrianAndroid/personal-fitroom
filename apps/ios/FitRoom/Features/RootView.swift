import SwiftUI

struct RootView: View {
    @Bindable var model: StudioViewModel
    /// 启动落在 2D 试穿：本阶段以「选衣服、看搭配」为主入口（3D 已归档，见 archive/3d-studio）
    @State private var selectedTab = 0
    /// 搭配 Tab 内的分段：设置页点「我的成片」时要能把人直接送到成片分段
    @State private var outfitsTabMode: OutfitsView.Mode = .outfits
    @State private var showingSettings = false

    var body: some View {
        TabView(selection: $selectedTab) {
            TryOn2DView(model: model, onOpenSettings: { showingSettings = true })
                .tabItem { Label("2D 试穿", systemImage: "square.grid.2x2.fill") }
                .tag(0)

            WardrobeView(model: model)
                .tabItem { Label("衣橱", systemImage: "tshirt.fill") }
                .tag(1)

            OutfitsView(model: model, selectedTab: $selectedTab, mode: $outfitsTabMode)
                .tabItem { Label("搭配", systemImage: "square.stack.fill") }
                .tag(2)
        }
        .tint(FitRoomTheme.accent)
        .sheet(isPresented: $showingSettings) {
            SettingsView(model: model) { mode in
                outfitsTabMode = mode
                selectedTab = 2
                showingSettings = false
            }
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
