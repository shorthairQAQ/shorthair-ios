import SwiftUI

struct LoginView: View {
    @Environment(\.colorScheme) private var colorScheme
    var appState: AppState

    @State private var password = ""
    @State private var showPassword = false
    @State private var rememberPassword = true
    @State private var showServerConfig = false
    @State private var serverInput = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var shakeTrigger: CGFloat = 0
    @FocusState private var passwordFocused: Bool

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 46)

                    // Brand Avatar + Editorial Title
                    VStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(p.primaryGradient)
                                .frame(width: 96, height: 96)
                                .opacity(0.28)
                                .blur(radius: 10)
                            Image("AvatarDefault")
                                .resizable()
                                .scaledToFill()
                                .frame(width: 86, height: 86)
                                .clipShape(Circle())
                                .overlay(
                                    Circle()
                                        .stroke(p.sakura.opacity(0.65), lineWidth: 2)
                                )
                                .shadow(color: p.shadowColor, radius: 14, x: 0, y: 6)
                        }

                        VStack(spacing: 5) {
                            Text("shorthair's studio")
                                .font(BlogFont.serif(25, weight: .semibold))
                                .foregroundStyle(p.ink)
                                .tracking(0.6)
                            Text("博客随身管理 · 说说 · 心情 · 终端")
                                .font(.system(size: 13))
                                .foregroundStyle(p.inkMuted)
                        }
                    }

                    // Paper Login Card
                    VStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("管理员密码")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(p.inkSecondary)

                            HStack(spacing: 10) {
                                Image(systemName: "key.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(p.rose.opacity(0.85))
                                Group {
                                    if showPassword {
                                        TextField("输入后台密码", text: $password)
                                    } else {
                                        SecureField("输入后台密码", text: $password)
                                    }
                                }
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled(true)
                                .submitLabel(.go)
                                .focused($passwordFocused)
                                .onSubmit { performLogin() }

                                Button {
                                    showPassword.toggle()
                                } label: {
                                    Image(systemName: showPassword ? "eye.slash" : "eye")
                                        .font(.system(size: 14))
                                        .foregroundStyle(p.inkMuted)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(p.cardSubBg)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(passwordFocused ? p.rose.opacity(0.65) : p.cardBorder, lineWidth: 1.2)
                                    )
                            )
                        }

                        Toggle(isOn: $rememberPassword) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("记住凭据（钥匙串加密）")
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(p.ink)
                                Text("会话过期后自动续签，无需反复输密码")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(p.inkMuted)
                            }
                        }
                        .tint(p.rose)

                        if let err = errorMessage, !err.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 12))
                                Text(err)
                                    .font(.system(size: 12.5))
                                    .multilineTextAlignment(.leading)
                            }
                            .foregroundStyle(p.danger)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(p.danger.opacity(0.10))
                            )
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        }

                        Button {
                            performLogin()
                        } label: {
                            HStack(spacing: 8) {
                                if isSubmitting {
                                    ProgressView()
                                        .controlSize(.small)
                                        .tint(.white)
                                }
                                Text(isSubmitting ? "正在验证…" : "进入后台")
                                    .font(.system(size: 16, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(p.roseButtonGradient)
                                    .opacity(password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.52 : 1.0)
                            )
                            .shadow(color: p.rose.opacity(0.28), radius: 10, x: 0, y: 5)
                        }
                        .disabled(isSubmitting || password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .buttonStyle(.plain)

                        // Server URL Disclosure
                        DisclosureGroup(isExpanded: $showServerConfig) {
                            VStack(alignment: .leading, spacing: 8) {
                                TextField("https://home.shorthair.dpdns.org:8443", text: $serverInput)
                                    .font(.system(size: 13, design: .monospaced))
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled(true)
                                    .keyboardType(.URL)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(p.cardSubBg)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .stroke(p.cardBorder, lineWidth: 1)
                                            )
                                    )

                                HStack {
                                    Text("默认直连线上博客，也可填局域网调试地址")
                                        .font(.system(size: 11))
                                        .foregroundStyle(p.inkMuted)
                                    Spacer()
                                    Button("恢复默认") {
                                        serverInput = BlogAPIClient.defaultBaseURL
                                        appState.api.baseURLString = BlogAPIClient.defaultBaseURL
                                    }
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(p.rose)
                                }
                            }
                            .padding(.top, 8)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "server.rack")
                                    .font(.system(size: 12))
                                Text("站点地址：\(displayHost)")
                                    .font(.system(size: 12))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(p.inkMuted)
                        }
                        .tint(p.inkMuted)
                    }
                    .blogPaperCard(cornerRadius: 22, padding: 22)
                    .modifier(ShakeEffect(animatableData: shakeTrigger))
                    .padding(.horizontal, 22)

                    Spacer(minLength: 32)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .background {
                BlogBackgroundView(snowfallEnabled: appState.snowfallEnabled)
            }
            .onAppear {
                serverInput = appState.api.baseURLString
            }
    }

    private var displayHost: String {
        URL(string: serverInput)?.host ?? serverInput
    }

    private func performLogin() {
        let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPassword.isEmpty, !isSubmitting else { return }

        let trimmedServer = serverInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedServer.isEmpty {
            appState.api.baseURLString = trimmedServer
        }

        passwordFocused = false
        errorMessage = nil
        isSubmitting = true
        Haptics.light()

        Task {
            do {
                try await appState.login(password: trimmedPassword, rememberPassword: rememberPassword)
                Haptics.success()
            } catch {
                Haptics.error()
                withAnimation(.easeInOut(duration: 0.25)) {
                    errorMessage = error.localizedDescription
                }
                withAnimation(.default) {
                    shakeTrigger += 1
                }
            }
            isSubmitting = false
        }
    }
}

private struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let offset = sin(animatableData * .pi * 4) * 8
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: 0))
    }
}
