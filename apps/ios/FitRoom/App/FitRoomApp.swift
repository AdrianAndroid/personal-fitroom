import SwiftUI

@main
struct FitRoomApp: App {
    @State private var model = StudioViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                // 自动化测试专用：把种子图灌进系统相册（没有 -fitroom.seed-photos 时什么都不做）
                .task {
                    // 只在测试参数下动相册；顺带把「参数到底有没有传进来」记一笔，排查用
                    SeedPhotoInstaller.writeLog("启动 args=\(ProcessInfo.processInfo.arguments.joined(separator: " "))")
                    // -fitroom.remove-album：把「FitRoom 测试」相册整个删掉（照片仍留在图库），只给自动化清理用
                    SeedPhotoInstaller.writeLog("分支 seed=\(SeedPhotoInstaller.isEnabled) remove=\(ProcessInfo.processInfo.arguments.contains("-fitroom.remove-album"))")
                    if ProcessInfo.processInfo.arguments.contains("-fitroom.remove-album") {
                        SeedPhotoInstaller.removeAlbum { SeedPhotoInstaller.writeLog($0) }
                    } else {
                        SeedPhotoInstaller.installIfNeeded()
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active {
                        model.flush()
                    }
                }
        }
    }
}
