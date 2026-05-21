import SwiftUI
import SwiftData

enum CreateFlowStep: Hashable {
    case templatePicker
    case eventEditor(UUID)
    case oneShotEditor
}

struct CreateMethodPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var path: [CreateFlowStep] = []

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AppBackground()

                VStack(spacing: 16) {
                    Text("予定を作成")
                        .font(.displayLg)
                        .foregroundStyle(Palette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)

                    Button {
                        path.append(.templatePicker)
                    } label: {
                        OptionCardLabel(
                            icon: "doc.on.doc",
                            title: "テンプレートから作成",
                            description: "繰り返し発生する予定（免許更新、健康診断、サブスクなど）"
                        )
                    }
                    .buttonStyle(.plain)

                    Button {
                        path.append(.oneShotEditor)
                    } label: {
                        OptionCardLabel(
                            icon: "sparkles",
                            title: "単発で作成",
                            description: "ライブのチケット、予約日など、一度きりの予定"
                        )
                    }
                    .buttonStyle(.plain)

                    Spacer()
                }
                .padding(.horizontal, 20)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Palette.inkSoft)
                    }
                }
            }
            .navigationDestination(for: CreateFlowStep.self) { step in
                switch step {
                case .templatePicker:
                    TemplatePickerView(onSelectTemplate: { templateID in
                        path.append(.eventEditor(templateID))
                    })
                case .eventEditor(let templateID):
                    EventEditorLookupView(templateID: templateID) {
                        dismiss()
                    }
                case .oneShotEditor:
                    OneShotEventEditorView(onSaved: { dismiss() })
                }
            }
        }
    }
}

struct EventEditorLookupView: View {
    @Query private var templates: [Template]
    let templateID: UUID
    var onSaved: (() -> Void)?

    init(templateID: UUID, onSaved: (() -> Void)? = nil) {
        self.templateID = templateID
        self.onSaved = onSaved
    }

    private var template: Template? {
        templates.first { $0.id == templateID }
    }

    var body: some View {
        if let template {
            EventEditorView(template: template, onSaved: onSaved)
        } else {
            Text("テンプレートが見つかりません")
                .foregroundStyle(Palette.inkSoft)
        }
    }
}

// MARK: - OptionCardLabel

struct OptionCardLabel: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Palette.ink)
                .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Text(description)
                    .font(.caption)
                    .foregroundStyle(Palette.inkSoft)
                    .multilineTextAlignment(.leading)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Palette.inkFaint)
        }
        .padding(20)
        .cardStyle()
    }
}
