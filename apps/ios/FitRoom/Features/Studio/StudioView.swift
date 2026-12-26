import SwiftUI
import UIKit

struct StudioView: View {
    @Bindable var model: StudioViewModel
    @State private var selectedSlot: GarmentSlot = .top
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
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 0) {
                        sceneHeader
                            .padding(.horizontal, 20)
                            .padding(.top, 8)

                        sceneArea
                            .frame(height: max(300, min(350, geometry.size.height * 0.40)))

                        controls
                            .padding(.horizontal, 16)
                            .padding(.bottom, 88)
                    }
                }
                .scrollIndicators(.hidden)
            }
            .background(FitRoomTheme.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await takeSnapshot() }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("分享当前 3D 搭配")
                    .disabled(isTakingSnapshot)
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
    }

    private var sceneHeader: some View {
        HStack(alignment: .top) {
            Button {
                showingProfile = true
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(FitRoomTheme.accentSoft)
                        .frame(width: 38, height: 38)
                        .overlay(Image(systemName: "person.fill").foregroundStyle(FitRoomTheme.accent))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("我的人偶")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FitRoomTheme.ink)
                        Text("\(Int(model.profile.heightCm)) cm · \(Int(model.profile.weightKg)) kg · 近似体型")
                            .font(.caption)
                            .foregroundStyle(FitRoomTheme.secondary)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(FitRoomTheme.secondary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("编辑人偶参数")

            Spacer()

            VStack(alignment: .trailing, spacing: 6) {
                Button {
                    model.resetCamera()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.body.weight(.medium))
                        .frame(width: 36, height: 36)
                        .background(.thinMaterial, in: Circle())
                }
                .accessibilityLabel("重置视角")

                Text(model.saveState.title)
                    .font(.caption2)
                    .foregroundStyle(saveColor)
            }
        }
    }

    private var saveColor: Color {
        if case .failed = model.saveState { return FitRoomTheme.warning }
        return FitRoomTheme.secondary
    }

    private var sceneArea: some View {
        ZStack(alignment: .bottom) {
            StudioSceneView(
                profile: model.profile,
                selections: model.selections,
                camera: model.camera,
                controller: sceneController
            )
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(.horizontal, 12)

            Text("拖动旋转 · 双指缩放")
                .font(.caption2)
                .foregroundStyle(FitRoomTheme.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, 12)
                .allowsHitTesting(false)

            if isTakingSnapshot {
                ProgressView()
                    .padding(14)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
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

    private var controls: some View {
        VStack(alignment: .leading, spacing: 14) {
            categoryRow
            currentGarmentHeader
            garmentList
            if model.selection(for: selectedSlot) != nil {
                colorControls
            }
            saveOutfitButton
        }
        .padding(16)
        .background(FitRoomTheme.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    /// 第一排：全部类别，横向滚动
    private var categoryRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(GarmentSlot.allCases) { slot in
                    categoryChip(slot)
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
        .accessibilityLabel("服装类别")
    }

    private func categoryChip(_ slot: GarmentSlot) -> some View {
        let selected = selectedSlot == slot
        let worn = model.selection(for: slot) != nil
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { selectedSlot = slot }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: slot.symbolName)
                    .font(.system(size: 13, weight: .medium))
                Text(slot.displayName)
                    .font(.subheadline.weight(.medium))
                if worn {
                    Circle()
                        .fill(selected ? FitRoomTheme.surface : FitRoomTheme.accent)
                        .frame(width: 5, height: 5)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .foregroundStyle(selected ? FitRoomTheme.surface : FitRoomTheme.secondary)
            .background(selected ? FitRoomTheme.accent : FitRoomTheme.background, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(slot.displayName)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var currentGarmentHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(model.asset(for: selectedSlot)?.name ?? "未选择\(selectedSlot.displayName)")
                    .font(.headline)
                    .foregroundStyle(FitRoomTheme.ink)
                Text(model.asset(for: selectedSlot)?.detail ?? "从下面挑一件，点到谁穿谁")
                    .font(.caption)
                    .foregroundStyle(FitRoomTheme.secondary)
            }
            Spacer()
            if model.selection(for: selectedSlot) != nil {
                Button("移除") { model.remove(selectedSlot) }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(FitRoomTheme.warning)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// 第二排：当前类别下的单品，横向滚动
    private var garmentList: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(GarmentCatalog.assets(for: selectedSlot)) { asset in
                    garmentButton(asset)
                }
                photoIntakeButton
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
        .accessibilityLabel("\(selectedSlot.displayName)单品")
    }

    /// 自家衣服的录入入口，能力尚未开放时只做说明
    private var photoIntakeButton: some View {
        Button {
            showingPhotoIntakeNotice = true
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(
                            FitRoomTheme.secondary.opacity(0.4),
                            style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])
                        )
                    Image(systemName: "camera.fill")
                        .font(.system(size: 19, weight: .light))
                        .foregroundStyle(FitRoomTheme.secondary)
                }
                .frame(width: 68, height: 54)
                Text("拍照录入")
                    .font(.caption2)
                    .lineLimit(1)
            }
            .frame(width: 76)
            .foregroundStyle(FitRoomTheme.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("拍照录入")
    }

    private var colorControls: some View {
        HStack(spacing: 12) {
            Text("颜色")
                .font(.subheadline)
                .foregroundStyle(FitRoomTheme.secondary)
            ForEach(GarmentColor.all) { color in
                colorButton(color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func colorButton(_ color: GarmentColor) -> some View {
        let selected = model.color(for: selectedSlot).id == color.id
        return Button {
            model.setColor(color, for: selectedSlot)
        } label: {
            Circle()
                .fill(Color(hex: color.hex))
                .frame(width: 28, height: 28)
                .overlay {
                    if selected {
                        Circle().stroke(FitRoomTheme.accent, lineWidth: 2)
                            .padding(-4)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(color.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var saveOutfitButton: some View {
        Button {
            suggestedOutfitName = model.currentOutfitName ?? "我的搭配 \(model.outfits.count + 1)"
            outfitName = ""
            showingSaveDialog = true
        } label: {
            Label(model.currentOutfitID == nil ? "保存为搭配" : "保存当前搭配", systemImage: "bookmark.fill")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .foregroundStyle(FitRoomTheme.surface)
                .background(FitRoomTheme.ink, in: RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(.plain)
    }

    private func garmentButton(_ asset: GarmentAsset) -> some View {
        let selected = model.selection(for: selectedSlot)?.assetID == asset.id
        return Button {
            model.select(asset)
        } label: {
            VStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(selected ? FitRoomTheme.accentSoft : FitRoomTheme.background)
                    Image(systemName: selectedSlot.symbolName)
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(FitRoomTheme.accent)
                }
                .frame(width: 68, height: 54)
                .overlay(alignment: .topTrailing) {
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(FitRoomTheme.accent)
                            .padding(5)
                    }
                }
                Text(asset.name)
                    .font(.caption2)
                    .lineLimit(1)
            }
            .frame(width: 76)
            .foregroundStyle(FitRoomTheme.ink)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(asset.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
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
