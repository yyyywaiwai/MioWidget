import SwiftUI

struct OnboardingFlowView: View {
    @Bindable var viewModel: AppViewModel
    let onFinish: () -> Void

    private enum Step: CaseIterable { case disclaimer, credentials }
    private enum Field { case mioId, password }
    private enum Submission { case idle, busy, failed }
    @State private var step = Step.disclaimer
    @State private var appearItems = false
    @State private var submission = Submission.idle
    @State private var showDebugTools = false
    @FocusState private var field: Field?

    var body: some View {
        VStack(spacing: 0) {
            progress
            TabView(selection: $step) {
                page(.disclaimer, title: "ご利用前のご確認", icon: "checklist.checked",
                     subtitle: "MioWidgetを安全にご利用いただくために、以下の内容をご確認ください。", content: highlights)
                page(.credentials, title: "ログイン設定", icon: "person.badge.key.fill",
                     subtitle: "IIJmioのmioID（またはメールアドレス）とパスワードを入力してください。", content: credentials)
            }
            .tabViewStyle(.page(indexDisplayMode: .never)).scrollDisabled(true)
        }
        .background {
            LinearGradient(colors: [Color.accentColor.opacity(0.08), .clear], startPoint: .top, endPoint: .bottom)
                .background(Color(.systemGroupedBackground)).ignoresSafeArea()
        }
        .sheet(isPresented: $showDebugTools) { NavigationStack { DebugToolsView() } }
    }

    private func go(to page: Step) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { step = page }
    }

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(Step.allCases, id: \.self) { item in
                Capsule().fill(step == item ? Color.accentColor : .secondary.opacity(0.2))
                    .frame(width: step == item ? 20 : 6, height: 6)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 36)
        .overlay(alignment: .leading) {
            if step == .credentials {
                Button { go(to: .disclaimer) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.secondary).frame(width: 36, height: 36)
                        .background(Color(.secondarySystemBackground), in: Circle())
                }
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal).padding(.top, 8)
    }

    private func page(_ page: Step, title: String, icon: String, subtitle: String, content: some View) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Image(systemName: icon).font(.system(size: 32, weight: .bold))
                        .foregroundStyle(Color.accentColor).frame(width: 70, height: 70)
                        .background(Color.accentColor.opacity(0.1), in: Circle()).padding(.vertical, 12)
                    Text(title).font(.system(.title2, design: .rounded, weight: .bold)).padding(.bottom, 6)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).padding(.horizontal, 24).padding(.bottom, 24)
                    content
                }
            }
            footer(login: page == .credentials)
        }
        .tag(page)
    }

    private var highlights: some View {
        VStack(spacing: 12) {
            highlight("非公式アプリ", icon: "exclamationmark.triangle.fill", color: .orange,
                      detail: "IIJmio公式のアプリではありません。開発者個人によるプロジェクトです。")
            highlight("プライバシー保護", icon: "lock.shield.fill", color: .green, delay: 0.08,
                      detail: "パスワードは端末のキーチェーンにのみ保存され、外部送信されません。")
            highlight("自己責任での利用", icon: "hand.raised.fill", color: .blue, delay: 0.16,
                      detail: "アプリの使用に伴うトラブル等について、一切の責任を負いかねます。")
        }
        .padding(.horizontal, 20).onAppear { appearItems = true }
    }

    private func highlight(_ title: String, icon: String, color: Color, delay: Double = 0, detail: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(color)
                .frame(width: 38, height: 38).background(color.opacity(0.1), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(.headline, design: .rounded))
                Text(detail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).lineSpacing(2)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
        .offset(y: appearItems ? 0 : 15).opacity(appearItems ? 1 : 0)
        .animation(.spring(response: 0.5, dampingFraction: 0.7).delay(delay), value: appearItems)
    }

    private var credentials: some View {
        VStack(spacing: 16) {
            VStack(spacing: 1) {
                input(.mioId, icon: "person.fill") {
                    TextField("mioID / メールアドレス", text: $viewModel.input.mioId)
                        .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Divider().padding(.leading, 44)
                input(.password, icon: "lock.fill") { SecureField("パスワード", text: $viewModel.input.password) }
            }
            .background(Color(.secondarySystemBackground)).clipShape(RoundedRectangle(cornerRadius: 16))
            if submission == .failed {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.circle.fill")
                        Text("ログインに失敗しました。IDとパスワードを確認してください。")
                    }
                    .foregroundStyle(.red)
                    Button("キャッシュ・レスポンス確認", systemImage: "ladybug") { showDebugTools = true }
                        .buttonStyle(.bordered).tint(.accentColor)
                }
                .font(.caption).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
            }
            Text("入力された資格情報は、デバイス内にのみ安全に保管されます。")
                .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, 4)
        }
        .padding(.horizontal, 24)
    }

    private func input(_ id: Field, icon: String, @ViewBuilder content: () -> some View) -> some View {
        let focused = field == id
        return HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 18)).frame(width: 24)
                .foregroundStyle(focused ? Color.accentColor : .secondary)
            content().font(.body).focused($field, equals: id)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(focused ? Color.accentColor.opacity(0.05) : .clear)
        .animation(.easeInOut(duration: 0.2), value: focused)
    }

    private func footer(login: Bool) -> some View {
        let enabled = !login || viewModel.canSubmit
        let busy = login && submission == .busy
        return VStack(spacing: 16) {
            if !login {
                Text("上記の内容に同意し、アプリを開始します。").font(.caption2).foregroundStyle(.secondary)
            }
            Button {
                if login { Task { await submit() } } else { go(to: .credentials) }
            } label: {
                HStack {
                    if busy { ProgressView().tint(.white).padding(.trailing, 8) }
                    Text(login ? (busy ? "認証中..." : "保存して利用開始") : "同意して次へ")
                        .font(.system(.headline, design: .rounded))
                }
                .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 56)
                .background {
                    if login { enabled ? Color.accentColor : Color.gray.opacity(0.3) }
                    else { LinearGradient(diagonal: [.accentColor, .accentColor.opacity(0.8)]) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .shadow(color: enabled ? Color.accentColor.opacity(0.2) : .clear, radius: 8, y: 4)
            }
            .disabled(busy || !enabled)
        }
        .padding(.horizontal, 24).padding(.top, login ? 16 : 12).padding(.bottom, 16)
    }

    private func submit() async {
        guard submission != .busy else { return }
        field = nil
        submission = .busy
        switch await viewModel.refresh() {
        case .success:
            submission = .idle
            onFinish()
        case .failure: submission = .failed
        }
    }
}
