import SwiftUI

struct OnboardingLoginView: View {
    @Bindable var viewModel: AppViewModel
    let onFinish: () -> Void

    private enum Field { case mioId, password }
    private enum Submission { case idle, busy, failed }
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var submission = Submission.idle
    @State private var showDebugTools = false
    @FocusState private var field: Field?

    var body: some View {
        OnboardingPage(pinsAction: verticalSizeClass != .compact) { height in
            let compact = height < 480
            let minimal = height < 320
            Spacer(minLength: AppSpacing.md).frame(maxHeight: minimal ? AppSpacing.xxl : 60)
            if !minimal {
                Image(systemName: "person.badge.key.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.pink.gradient, .blue.gradient)
                    .frame(width: 104, height: compact ? 52 : 96)
                    .accessibilityHidden(true)
                    .padding(.bottom, compact ? AppSpacing.sm : AppSpacing.xl)
            }
            Text("IIJmioにログイン")
                .font(compact ? .title.bold() : .largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            if !minimal || field == nil {
                Text("mioIDまたは登録メールアドレスと\nパスワードを入力してください。")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, AppSpacing.sm)
            }

            fields.padding(.top, compact ? AppSpacing.lg : 36)
            if submission == .failed {
                loginError.padding(.top, AppSpacing.lg)
            }
            Spacer(minLength: AppSpacing.lg)
            if !compact {
                Image(systemName: "lock.shield.fill")
                    .font(.title)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                    .padding(.bottom, AppSpacing.sm)
            }
            Text("ログイン情報はキーチェーンに保存されます。\n「設定」でログアウトすると削除されます。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } action: {
            Button(action: submit) {
                HStack {
                    if submission == .busy { ProgressView().controlSize(.small) }
                    Text(submission == .busy ? "ログイン中…" : "保存して利用開始")
                }
                .frame(maxWidth: .infinity, minHeight: 28)
            }
            .disabled(submission == .busy || !viewModel.canSubmit)
        }
        .multilineTextAlignment(.center)
        .navigationBarBackButtonHidden(submission == .busy)
        .sheet(isPresented: $showDebugTools) { NavigationStack { DebugToolsView() } }
    }

    private var fields: some View {
        VStack(spacing: 0) {
            input(.mioId, icon: "person.fill") {
                TextField("mioIDまたはメールアドレス", text: $viewModel.input.mioId)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .onSubmit { field = .password }
            }
            Divider().padding(.leading, 52)
            input(.password, icon: "lock.fill") {
                SecureField("パスワード", text: $viewModel.input.password)
                    .textContentType(.password)
                    .submitLabel(.go)
                    .onSubmit(submit)
            }
        }
        .multilineTextAlignment(.leading)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: AppRadius.lg))
        .disabled(submission == .busy)
    }

    private func input(_ id: Field, icon: String, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: AppSpacing.md) {
            Image(systemName: icon)
                .frame(width: 24)
                .foregroundStyle(field == id ? Color.accentColor : .secondary)
                .accessibilityHidden(true)
            content()
                .focused($field, equals: id)
                .padding(.vertical, AppSpacing.lg)
        }
        .padding(.horizontal, AppSpacing.lg)
    }

    private var loginError: some View {
        VStack(spacing: AppSpacing.xs) {
            Label("ログインできませんでした。入力内容と通信環境を確認してください。", systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(.red)
            Button("キャッシュ・レスポンス確認", systemImage: "ladybug") { showDebugTools = true }
                .frame(minHeight: 44)
        }
        .font(.subheadline)
    }

    private func submit() {
        guard submission != .busy, viewModel.canSubmit else { return }
        field = nil
        submission = .busy
        Task {
            switch await viewModel.refresh() {
            case .success:
                submission = .idle
                onFinish()
            case .failure:
                submission = .failed
            }
        }
    }
}
