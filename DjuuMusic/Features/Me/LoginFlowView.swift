import SwiftUI

/// 双通道登录（复刻站点）：
/// - 手机号 + 短信（/user/mlogin 流程，滑块拼图换 token 后 /code/sendSms）
/// - 账号密码（/user/login，服务端风控要求时补 4 位图形验证码）
/// 勾选记住密码后，会话失效（109）时可静默重登，无需手动登录。
struct LoginFlowView: View {
    var onSuccess: () -> Void

    @Environment(\.dismiss) private var dismiss

    private enum Mode: String, CaseIterable {
        case sms = "验证码登录"
        case password = "密码登录"
    }

    @State private var mode: Mode = .sms

    // 短信通道
    @State private var mobile = ""
    @State private var smsCode = ""
    @State private var showSliderCaptcha = false
    @State private var countdown = 0
    @State private var countdownTimer: Timer?

    // 密码通道
    @State private var account = ""
    @State private var password = ""
    @State private var rememberPassword = true
    @State private var needCaptcha = false
    @State private var imgCaptcha = ""
    @State private var captchaImage: Data?

    @State private var agreed = false
    @State private var isSubmitting = false
    @State private var alertMessage: String?
    @State private var showToast = false
    @State private var toastText = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Image(systemName: "music.note.house.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(Color.accentColor)
                    .padding(.top, 20)

                Picker("登录方式", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)

                VStack(spacing: 14) {
                    switch mode {
                    case .sms:
                        phoneField
                        codeField
                    case .password:
                        accountField
                        passwordField
                        if needCaptcha { captchaRow }
                        rememberRow
                    }
                    agreementRow
                    loginButton
                }
                .padding(.horizontal, 24)

                Spacer()
            }
            .navigationTitle("登录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
            }
            .sheet(isPresented: $showSliderCaptcha) {
                SliderCaptchaView { token in
                    Task { await requestSms(token: token) }
                }
            }
            .alert("提示", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } })) {
                Button("好的", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
            .overlay {
                if showToast {
                    VStack {
                        Text(toastText)
                            .font(.footnote)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .glassEffect(.regular.interactive(), in: .capsule)
                    }
                    .transition(.opacity)
                }
            }
            .onDisappear { countdownTimer?.invalidate() }
        }
    }

    // MARK: - Fields

    private var phoneField: some View {
        HStack {
            Text("+86")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TextField("手机号码", text: $mobile)
                .keyboardType(.numberPad)
                .textContentType(.telephoneNumber)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
    }

    private var codeField: some View {
        HStack(spacing: 10) {
            TextField("验证码", text: $smsCode)
                .keyboardType(.numberPad)
            // 不用 glassEffect：嵌在外层输入框的玻璃内会产生文字叠影，改实底胶囊。
            Button {
                guard validatePhone() else { return }
                showSliderCaptcha = true
            } label: {
                Text(countdown > 0 ? "\(countdown)秒" : "获取验证码")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(countdown > 0 ? Color.secondary : Color.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(countdown > 0 ? Color.gray.opacity(0.35) : Color.accentColor,
                                in: .capsule)
            }
            .buttonStyle(.plain)
            .disabled(countdown > 0)
        }
        .padding(.leading, 14)
        .padding(.vertical, 4)
        .padding(.trailing, 4)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
    }

    private var accountField: some View {
        TextField("账号 / 手机号 / 邮箱", text: $account)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
    }

    private var passwordField: some View {
        SecureField("密码", text: $password)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
    }

    /// 服务端风控要求时的 4 位图形验证码（/code/img，与登录同会话提交）。
    private var captchaRow: some View {
        HStack(spacing: 10) {
            TextField("图形验证码", text: $imgCaptcha)
                .keyboardType(.numberPad)
            Button {
                refreshCaptcha()
            } label: {
                Group {
                    if let data = captchaImage,
                       let image = UIImage(data: data) {
                        Image(uiImage: image)
                            .resizable()
                            .interpolation(.none)
                            .scaledToFit()
                            .frame(width: 86, height: 32)
                    } else {
                        Text("点我刷新")
                            .font(.caption)
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 14)
        .padding(.vertical, 4)
        .padding(.trailing, 4)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
    }

    private var rememberRow: some View {
        HStack {
            Button {
                rememberPassword.toggle()
            } label: {
                Image(systemName: rememberPassword ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(rememberPassword ? Color.accentColor : .secondary)
            }
            Text("记住密码，登录过期后自动续登")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    private var agreementRow: some View {
        HStack(alignment: .top, spacing: 8) {
            Button {
                agreed.toggle()
            } label: {
                Image(systemName: agreed ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(agreed ? Color.accentColor : .secondary)
            }
            Text("我已阅读并同意《用户服务协议》与《隐私政策》")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var loginButton: some View {
        Button {
            Task { await submit() }
        } label: {
            Group {
                if isSubmitting {
                    ProgressView().tint(.white)
                } else {
                    Text("登录").bold()
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .disabled(isSubmitting)
    }

    // MARK: - Actions

    private func validatePhone() -> Bool {
        let trimmed = mobile.trimmingCharacters(in: .whitespaces)
        guard trimmed.count == 11, trimmed.hasPrefix("1"),
              let _ = Int(trimmed) else {
            alertMessage = "请输入正确的手机号码"
            return false
        }
        mobile = trimmed
        return true
    }

    private func requestSms(token: String) async {
        do {
            let message = try await DjuuAPI.sendSms(mobile: mobile, token: token)
            toastText = message
            withAnimation { showToast = true }
            try? await Task.sleep(for: .seconds(2))
            withAnimation { showToast = false }
            startCountdown()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func startCountdown() {
        countdown = 60
        countdownTimer?.invalidate()
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { timer in
            Task { @MainActor in
                countdown -= 1
                if countdown <= 0 { timer.invalidate() }
            }
        }
    }

    private func refreshCaptcha() {
        imgCaptcha = ""
        Task {
            captchaImage = try? await DjuuAPI.imageCaptcha()
        }
    }

    private func submit() async {
        guard agreed else {
            alertMessage = "您需要阅读并同意《用户服务协议》与《隐私政策》才能继续"
            return
        }
        if mode == .sms {
            await submitSms()
        } else {
            await submitPassword()
        }
    }

    private func submitSms() async {
        guard validatePhone() else { return }
        guard smsCode.count == 4 else {
            alertMessage = "验证码不正确"
            return
        }
        isSubmitting = true
        do {
            let profile = try await DjuuAPI.login(mobile: mobile, smsCode: smsCode)
            LocalStore.login(profile)
            onSuccess()
            dismiss()
        } catch {
            alertMessage = error.localizedDescription
        }
        isSubmitting = false
    }

    private func submitPassword() async {
        let trimmed = account.trimmingCharacters(in: .whitespaces)
        guard (2...60).contains(trimmed.count) else {
            alertMessage = "请填写账号"
            return
        }
        account = trimmed
        guard (4...18).contains(password.count) else {
            alertMessage = "密码不正确"
            return
        }
        if needCaptcha && imgCaptcha.count != 4 {
            alertMessage = "图形验证码不正确"
            return
        }
        isSubmitting = true
        do {
            let profile = try await DjuuAPI.passwordLogin(
                username: account, password: password, captcha: imgCaptcha)
            if rememberPassword {
                LocalStore.saveAutoLogin(username: account, password: password)
            }
            LocalStore.login(profile)
            onSuccess()
            dismiss()
        } catch DjuuError.captchaRequired {
            needCaptcha = true
            refreshCaptcha()
            alertMessage = "服务端要求输入图形验证码，请查看图片后重试"
        } catch {
            alertMessage = error.localizedDescription
            if needCaptcha { refreshCaptcha() }
        }
        isSubmitting = false
    }
}
