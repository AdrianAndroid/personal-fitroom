import SwiftUI

struct RootView: View {
    @Bindable var model: StudioViewModel
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            StudioView(model: model)
                .tabItem { Label("试衣间", systemImage: "cube.fill") }
                .tag(0)

            WardrobeView(model: model, openStudio: { selectedTab = 0 })
                .tabItem { Label("衣橱", systemImage: "tshirt.fill") }
                .tag(1)

            OutfitsView(model: model, openStudio: { selectedTab = 0 })
                .tabItem { Label("搭配", systemImage: "square.stack.fill") }
                .tag(2)

            LooksView()
                .tabItem { Label("成片", systemImage: "photo.stack.fill") }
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
