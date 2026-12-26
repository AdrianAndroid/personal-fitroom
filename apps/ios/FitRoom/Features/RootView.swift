import SwiftUI

struct RootView: View {
    @Bindable var model: StudioViewModel
    /// 打开 App 先看成片：本阶段以 2D 搭配图为主入口
    @State private var selectedTab = 0
    private static let studioTab = 1

    var body: some View {
        TabView(selection: $selectedTab) {
            LooksView()
                .tabItem { Label("成片", systemImage: "photo.stack.fill") }
                .tag(0)

            StudioView(model: model)
                .tabItem { Label("3D 试穿", systemImage: "cube.fill") }
                .tag(Self.studioTab)

            WardrobeView(model: model, openStudio: { selectedTab = Self.studioTab })
                .tabItem { Label("衣橱", systemImage: "tshirt.fill") }
                .tag(2)

            OutfitsView(model: model, openStudio: { selectedTab = Self.studioTab })
                .tabItem { Label("搭配", systemImage: "square.stack.fill") }
                .tag(3)
        }
        .tint(FitRoomTheme.accent)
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
