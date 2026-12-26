import SwiftUI

struct RootView: View {
    @Bindable var model: StudioViewModel
    /// 打开 App 先进 2D 试穿：本阶段以「选衣服、看搭配」为主入口
    @State private var selectedTab = 0
    private static let tryOn2DTab = 0
    private static let studioTab = 1

    var body: some View {
        TabView(selection: $selectedTab) {
            TryOn2DView()
                .tabItem { Label("2D 试穿", systemImage: "square.grid.2x2.fill") }
                .tag(Self.tryOn2DTab)

            StudioView(model: model)
                .tabItem { Label("3D 试穿", systemImage: "cube.fill") }
                .tag(Self.studioTab)

            WardrobeView(model: model, openStudio: { selectedTab = Self.studioTab })
                .tabItem { Label("衣橱", systemImage: "tshirt.fill") }
                .tag(2)

            OutfitsView(model: model, openStudio: { selectedTab = Self.studioTab })
                .tabItem { Label("搭配", systemImage: "square.stack.fill") }
                .tag(3)

            LooksView()
                .tabItem { Label("成片", systemImage: "photo.stack.fill") }
                .tag(4)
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
