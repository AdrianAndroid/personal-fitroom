import SwiftUI
import UIKit

/// 3D 试穿：与 2D 同一骨架——左侧场景卡、右侧固定窄栏、点栏位从右滑出「全部栏目」浮层。
struct StudioView: View {
    @Bindable var model: StudioViewModel
    @State private var showingPicker = false
    @State private var showingProfile = false
    @State private var showingSaveDialog = false
    @State private var outfitName = ""
    @State private var suggestedOutfitName = "未命名搭配"
    @State private var shareImage: UIImage?
    @State private var isTakingSnapshot = false
    @State private var lastDragLocation: CGPoint?
    @State private var lastMagnification: CGFloat = 1
    @State private var showingPhotoIntakeNotice = false
    @State private var sceneController = StudioSceneController()

    var body: some View {
        VStack(spacing: 10) {
            header
            HStack(spacing: 10) {
                sceneCard
                TryOnRail(rows: railRows, width: 62) { _ in
                    openPicker()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(FitRoomTheme.background.ignoresSafeArea())
        .overlay {
            SlideInPicker(isPresented: $showingPicker, title: "选择单品") {
                pickerSections
            }
        }
        .sheet(isPresented: $showingProfile) {
            AvatarProfileEditor(profile: model.profile) { newProfile in
                do {
                    try model.saveProfile(newProfile)
                    showingProfile = false
                } catch {
                    // Editor constrains all values; keep the sheet open if validation fails.
                }
            }
            .presentationDetents([.medium, .large])
        }
        .alert("保存搭配", isPresented: $showingSaveDialog) {
            TextField(suggestedOutfitName, text: $outfitName)
                .accessibilityIdentifier("outfitNameField")
            Button("取消", role: .cancel) {}
            Button("保存") {
                model.saveCurrentOutfit(name: outfitName.isEmpty ? suggestedOutfitName : outfitName)
            }
        } message: {
            Text(model.currentOutfitID == nil ? "将当前人偶和衣服保存为一套搭配。" : "更新当前搭配的名称与内容。")
        }
        .alert("拍照录入开发中", isPresented: $showingPhotoIntakeNotice) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("当前仅提供内置占位单品。照片生成 3D 衣服还在开发，开放后你可以把自家衣服拍照录进来。")
        }
        .sheet(item: $shareImage) { image in
            ActivityView(activityItems: [image])
        }
    }

    // MARK: - 顶部状态

    private var header: some View {
        HStack(spacing: 8) {
            Button {
                showingProfile = true
            } label: {
                HStack(spacing: 7) {
                    Circle()
                        .fill(FitRoomTheme.accentSoft)
                        .frame(width: 26, height: 26)
                        .overlay(
                            Image(systemName: "person.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(FitRoomTheme.accent)
                        )
                    VStack(alignment: .leading, spacing: 0) {
                        Text("我的人偶")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(FitRoomTheme.ink)
                        Text("\(Int(model.profile.heightCm)) cm · \(Int(model.profile.weightKg)) kg · 近似体型")
                            .font(.system(size: 9))
                            .foregroundStyle(FitRoomTheme.secondary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(FitRoomTheme.surface, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("编辑人偶参数")

            Spacer(minLength: 4)

            Button {
                model.resetCamera()
            } label: {
                badge("arrow.counterclockwise")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("重置视角")

            Button {
                Task { await takeSnapshot() }
            } label: {
                badge("square.and.arrow.up")
            }
            .buttonStyle(.plain)
            .disabled(isTakingSnapshot)
            .accessibilityLabel("分享当前 3D 搭配")

            Button {
                suggestedOutfitName = model.currentOutfitName ?? "我的搭配 \(model.outfits.count + 1)"
                outfitName = ""
                showingSaveDialog = true
            } label: {
                badge("bookmark.fill")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.currentOutfitID == nil ? "保存为搭配" : "保存当前搭配")
        }
        .frame(height: 34)
    }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(FitRoomTheme.ink)
            .frame(width: 34, height: 34)
            .background(FitRoomTheme.surface, in: Circle())
            .overlay(Circle().stroke(FitRoomTheme.ink.opacity(0.08)))
    }

    // MARK: - 场景

    private var sceneCard: some View {
        ZStack(alignment: .bottom) {
            StudioSceneView(
                profile: model.profile,
                selections: model.selections,
                camera: model.camera,
                controller: sceneController
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Text("拖动旋转 · 双指缩放")
                .font(.system(size: 10))
                .foregroundStyle(FitRoomTheme.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 12)
                .allowsHitTesting(false)

            if isTakingSnapshot {
                ProgressView()
                    .padding(14)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }

            if case .failed = model.saveState {
                Text(model.saveState.title)
                    .font(.system(size: 9))
                    .foregroundStyle(FitRoomTheme.warning)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 44)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FitRoomTheme.background)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(FitRoomTheme.ink.opacity(0.06))
        )
        .contentShape(Rectangle())
        .gesture(dragGesture)
        .simultaneousGesture(magnificationGesture)
        .accessibilityLabel("3D 人偶预览")
        .accessibilityHint("拖动旋转，双指缩放；也可以使用重置视角按钮")
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                guard let previous = lastDragLocation else {
                    lastDragLocation = value.location
                    return
                }
                model.camera.orbit(
                    deltaX: Double(value.location.x - previous.x),
                    deltaY: Double(value.location.y - previous.y)
                )
                lastDragLocation = value.location
            }
            .onEnded { _ in
                lastDragLocation = nil
                model.finishCameraInteraction()
            }
    }

    private var magnificationGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let delta = value.magnification / lastMagnification
                model.camera.zoom(scale: Double(delta))
                lastMagnification = value.magnification
            }
            .onEnded { _ in
                lastMagnification = 1
                model.finishCameraInteraction()
            }
    }

    // MARK: - 右侧窄栏

    private var railRows: [RailButton] {
        GarmentSlot.allCases.map { slot in
            RailButton(
                id: slot.rawValue,
                title: slot.displayName,
                symbolName: slot.symbolName,
                thumbnailTextureID: model.asset(for: slot)?.textureID
            )
        }
    }

    // MARK: - 浮层内容：全部栏目

    @ViewBuilder
    private var pickerSections: some View {
        ForEach(GarmentSlot.allCases) { slot in
            PickerSection(title: slot.displayName) {
                if model.selection(for: slot) != nil {
                    Button {
                        model.remove(slot)
                        closePicker()
                    } label: {
                        GarmentTile(title: "不穿", symbolName: "xmark", removalStyle: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("移除\(slot.displayName)")
                }

                ForEach(GarmentCatalog.assets(for: slot)) { asset in
                    let isWorn = model.selection(for: slot)?.assetID == asset.id
                    Button {
                        model.select(asset)
                        closePicker()
                    } label: {
                        GarmentTile(asset: asset, isSelected: isWorn)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(asset.name)
                    .accessibilityAddTraits(isWorn ? .isSelected : [])
                }

                if slot != .bag && slot != .eyewear {
                    Button {
                        showingPhotoIntakeNotice = true
                    } label: {
                        GarmentTile(title: "拍照录入", symbolName: "camera.fill")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("拍照录入")
                }
            }
        }
    }

    // MARK: - 动作

    private func openPicker() {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.88)) {
            showingPicker = true
        }
    }

    private func closePicker() {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) {
            showingPicker = false
        }
    }

    private func takeSnapshot() async {
        isTakingSnapshot = true
        shareImage = await sceneController.snapshot()
        isTakingSnapshot = false
    }
}

extension UIImage: @retroactive Identifiable {
    public var id: ObjectIdentifier { ObjectIdentifier(self) }
}

private struct ActivityView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
