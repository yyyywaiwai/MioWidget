import SwiftUI

/// GAPI に送る My IIJmio のバージョンを、App Store の最新版か手入力で設定する。
struct GAPIAppVersionView: View {
    let viewModel: AppViewModel
    @State private var draft = ""
    @State private var lookup = Lookup.idle
    @FocusState private var isEditing: Bool

    private enum Lookup: Equatable {
        case idle, loading, failed
        case applied(MyIIJmioAppStoreLookup.Release)
    }

    private var draftVersion: String? { GAPIAppVersion.validated(draft) }

    var body: some View {
        Form {
            Section {
                LabeledContent("使用中のバージョン") {
                    Text(viewModel.gapiAppVersion).monospacedDigit()
                }
                LabeledContent("設定") {
                    Text(viewModel.gapiAppVersionOverride == nil ? "既定値" : "変更済み")
                }
            } footer: {
                Text("MioWidget は My IIJmio 公式アプリのバージョンを付けて GAPI に接続します。変更すると、次の更新時に保存済みのログイン情報で再ログインします。")
            }
            latestSection
            manualSection
            Section {
                Button("既定値（\(GAPIAppVersion.defaultValue)）に戻す") {
                    lookup = .idle
                    apply(nil)
                }
                .disabled(viewModel.gapiAppVersionOverride == nil)
            }
        }
        .scrollContentBackground(.hidden)
        .background(DashboardBackground())
        .navigationTitle("アプリバージョン")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { draft = viewModel.gapiAppVersion }
    }

    private var latestSection: some View {
        Section {
            Button(action: fetchLatest) {
                HStack {
                    Label("App Store の最新版を設定", systemImage: "arrow.down.circle")
                    Spacer()
                    if lookup == .loading { ProgressView() }
                }
            }
            .disabled(lookup == .loading)
        } header: {
            Text("App Store")
        } footer: {
            switch lookup {
            case .idle, .loading:
                Text("App Store で公開中の My IIJmio のバージョンを取得して設定します。")
            case .applied(let release):
                Text(appliedMessage(release))
            case .failed:
                Text("最新のバージョンを取得できませんでした。通信環境を確認して、もう一度お試しください。")
                    .foregroundStyle(.red)
            }
        }
    }

    private var manualSection: some View {
        Section {
            HStack {
                TextField(GAPIAppVersion.defaultValue, text: $draft)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .monospacedDigit()
                    .submitLabel(.done)
                    .focused($isEditing)
                    .onSubmit(saveDraft)
                    .accessibilityLabel("バージョン")
                Button("保存", action: saveDraft)
                    .buttonStyle(.borderless)
                    .disabled(draftVersion == nil || draftVersion == viewModel.gapiAppVersion)
            }
        } header: {
            Text("手動で設定")
        } footer: {
            if !draft.isEmpty, draftVersion == nil {
                Text("「\(GAPIAppVersion.defaultValue)」のように、数字とピリオドで入力してください。")
                    .foregroundStyle(.red)
            }
        }
    }

    private func appliedMessage(_ release: MyIIJmioAppStoreLookup.Release) -> String {
        let date = release.releasedAt.map { "（\($0.formatted(date: .long, time: .omitted))公開）" } ?? ""
        return "My IIJmio \(release.version)\(date)を設定しました。"
    }

    private func saveDraft() {
        guard let version = draftVersion, version != viewModel.gapiAppVersion else { return }
        isEditing = false
        lookup = .idle
        apply(version)
    }

    private func apply(_ version: String?) {
        viewModel.setGAPIAppVersion(version)
        draft = viewModel.gapiAppVersion
    }

    private func fetchLatest() {
        isEditing = false
        lookup = .loading
        Task {
            do {
                let release = try await MyIIJmioAppStoreLookup.shared.latestRelease()
                apply(release.version)
                lookup = .applied(release)
            } catch {
                lookup = .failed
            }
        }
    }
}
