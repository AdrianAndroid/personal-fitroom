import SwiftUI

struct AvatarProfileEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: AvatarProfile
    @State private var errorMessage: String?
    let onSave: (AvatarProfile) -> Void

    init(profile: AvatarProfile, onSave: @escaping (AvatarProfile) -> Void) {
        _draft = State(initialValue: profile)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    parameterSlider(
                        title: "身高",
                        value: $draft.heightCm,
                        range: 140...210,
                        step: 1,
                        unit: "cm",
                        format: "%.0f"
                    )
                    parameterSlider(
                        title: "体重",
                        value: $draft.weightKg,
                        range: 40...200,
                        step: 1,
                        unit: "kg",
                        format: "%.0f"
                    )
                } header: {
                    Text("基础参数")
                }

                Section("体型调整") {
                    parameterSlider(title: "腰身", value: $draft.waist, range: -1...1, step: 0.05, unit: "", format: "%+.2f")
                    parameterSlider(title: "肩宽", value: $draft.shoulder, range: -1...1, step: 0.05, unit: "", format: "%+.2f")
                    Button("恢复默认体型调整") {
                        draft.waist = 0
                        draft.shoulder = 0
                    }
                }

                Section {
                    Label(
                        "人偶仅由参数生成，展示近似体型，不是照片量体或真实身体重建。",
                        systemImage: "info.circle"
                    )
                    .font(.footnote)
                    .foregroundStyle(FitRoomTheme.secondary)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("我的人偶")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        do {
                            try draft.validate()
                            onSave(draft)
                        } catch {
                            errorMessage = error.localizedDescription
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func parameterSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        unit: String,
        format: String
    ) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: format, value.wrappedValue) + (unit.isEmpty ? "" : " \(unit)"))
                    .monospacedDigit()
                    .foregroundStyle(FitRoomTheme.secondary)
            }
            Slider(value: value, in: range, step: step)
                .tint(FitRoomTheme.accent)
                .accessibilityValue(String(format: format, value.wrappedValue) + unit)
        }
        .padding(.vertical, 3)
    }
}
