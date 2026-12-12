import SwiftUI

struct SettingsLogoutSection: View {
    let performLogout: () throws -> Void
    @State private var errorMessage: String?

    var body: some View {
        Section {
            ConfirmButton(prompt: "保存済みの資格情報を削除してログアウトしますか?", confirm: "ログアウト") {
                do { try performLogout() }
                catch { errorMessage = error.localizedDescription }
            } label: {
                Label("ログアウト", systemImage: "rectangle.portrait.and.arrow.right").foregroundStyle(.red)
                    .frame(maxWidth: .infinity)
            }
        } footer: {
            Text("ログアウトするとキーチェーンの資格情報が削除され、次回起動時に再設定が必要です。").font(.footnote)
        }
        .alert("ログアウトに失敗しました", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage ?? "") }
    }
}

struct ConfirmButton<Label: View>: View {
    let prompt: String
    var confirm = "削除"
    var role: ButtonRole? = .destructive
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var isPresented = false

    var body: some View {
        Button(role: role, action: { isPresented = true }, label: label)
            .alert(prompt, isPresented: $isPresented) {
                Button(confirm, role: .destructive, action: action)
                Button("キャンセル", role: .cancel) {}
            }
    }
}
