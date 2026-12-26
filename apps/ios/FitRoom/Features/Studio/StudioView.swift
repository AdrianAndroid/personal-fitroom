import SwiftUI
import UIKit

/// 3D 试穿：与 2D 同一套骨架——全屏场景 + 右侧分类竖栏 + 锚定单品条，单屏无滚动。
struct StudioView: View {
    @Bindable var model: StudioViewModel
    @State private var activeID: String? = GarmentSlot.top.rawValue
    @State private var railCollapsed = false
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

    private var activeSlot: GarmentSlot? {
        activeID.flatMap(GarmentSlot.init(rawValue:))
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = SlotRailLayout(
                rowCount: rows.count,
                containerSize: geometry.size,
                collapsed: railCollapsed
            )

            ZStack(alignment: .topLeading) {
                scene(in: geometry, railWidth: layout.width)
                overlayHeader

                SlotRail(
                    rows: rows,
                    layout: layout,
                    activeID: $activeID,
                    collapsed: $railCollapsed
                )

                if let slot = activeSlot,
                   let index = rows.firstIndex(where: { $0.id == slot.rawValue }) {
                    AnchoredStrip(layout: layout, anchorIndex: index) {
                        stripContent(for: slot)
                    }
                    .accessibilityIdentifier("studioStrip-\(slot.rawValue)")
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: activeID)
            .animation(.spring(response: 0.32, dampingFraction: 0.86), value: railCollapsed)
        }
        .background(FitRoomTheme.background.ignoresSafeArea())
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

    // MARK: - 竖栏

    private var rows: [SlotRailRow] {
        GarmentSlot.allCases.map { slot in
            SlotRailRow(
                id: slot.rawValue,
                title: slot.displayName,
                symbolName: slot.symbolName,
                thumbnailTextureID: model.asset(for: slot)?.textureID
            )
        }
    }

    // MARK: - 场景

    private func scene(in geometry: GeometryProxy, railWidth: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            StudioSceneView(
                profile: model.profile,
                selections: model.selections,
                camera: model.camera,
                controller: sceneController
            )
            .frame(
                width: max(geometry.size.width - railWidth - 12, 160),
                height: geometry.size.height,
                alignment: .leading
            )
            .clipped()
            .ignoresSafeArea()

            Text("拖动旋转 · 双指缩放")
                .font(.system(size: 10))
                .foregroundStyle(FitRoomTheme.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 16)
                .allowsHitTesting(false)

            if isTakingSnapshot {
                ProgressView()
                    .padding(14)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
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

    // MARK: - 左上浮层：人偶 + 动作

    private var overlayHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                showingProfile = true
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(FitRoomTheme.accentSoft)
                        .frame(width: 30, height: 30)
                        .overlay(
                            Image(systemName: "person.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(FitRoomTheme.accent)
                        )
                    VStack(alignment: .leading, spacing: 1) {
                        Text("我的人偶")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(FitRoomTheme.ink)
                        Text("\(Int(model.profile.heightCm)) cm · \(Int(model.profile.weightKg)) kg · 近似体型")
                            .font(.system(size: 9))
                            .foregroundStyle(FitRoomTheme.secondary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("编辑人偶参数")

            HStack(spacing: 8) {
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

            if case .failed = model.saveState {
                Text(model.saveState.title)
                    .font(.system(size: 9))
                    .foregroundStyle(FitRoomTheme.warning)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule())
            }
        }
        .padding(.leading, 12)
        .padding(.top, 8)
    }

    private func badge(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(FitRoomTheme.ink)
            .frame(width: 34, height: 34)
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().stroke(FitRoomTheme.ink.opacity(0.08)))
    }

    // MARK: - 单品条内容

    @ViewBuilder
    private func stripContent(for slot: GarmentSlot) -> some View {
        let wornID = model.selection(for: slot)?.assetID

        if wornID != nil {
            Button {
                model.remove(slot)
            } label: {
                GarmentTile(title: "不穿", symbolName: "xmark", removalLabel: "不穿")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("移除\(slot.displayName)")
        }

        ForEach(GarmentCatalog.assets(for: slot)) { asset in
            Button {
                model.select(asset)
            } label: {
                GarmentTile(asset: asset, isSelected: wornID == asset.id)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(asset.name)
            .accessibilityAddTraits(wornID == asset.id ? .isSelected : [])
        }

        Button {
            showingPhotoIntakeNotice = true
        } label: {
            GarmentTile(title: "拍照录入", symbolName: "camera.fill")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("拍照录入")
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
