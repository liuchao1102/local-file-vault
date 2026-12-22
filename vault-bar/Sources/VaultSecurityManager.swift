import Foundation
import LocalAuthentication
import AppKit

/// Vault 保险库生物识别隐私锁（原生 LocalAuthentication：支持 Touch ID / Apple Watch / 系统登录密码）
final class VaultSecurityManager: ObservableObject {
    static let shared = VaultSecurityManager()

    private let enabledKey = "VBPrefVaultLockEnabled"
    private let autoLockMinKey = "VBPrefVaultAutoLockMin"

    @Published var isLockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isLockEnabled, forKey: enabledKey)
            if !isLockEnabled {
                isUnlocked = true
                cancelIdleTimer()
            } else {
                isUnlocked = false
            }
        }
    }

    /// 0 表示关闭 Vault 窗口后立即重新锁定；>0 表示闲置 N 分钟后自动锁定
    @Published var autoLockMinutes: Int {
        didSet {
            UserDefaults.standard.set(autoLockMinutes, forKey: autoLockMinKey)
        }
    }

    static let didLockNotification = Notification.Name("VaultSecurityDidLockNotification")

    @Published private(set) var isUnlocked: Bool = true
    private var idleLockTimer: Timer?

    private init() {
        let enabled = UserDefaults.standard.bool(forKey: enabledKey)
        self.isLockEnabled = enabled
        self.autoLockMinutes = UserDefaults.standard.object(forKey: autoLockMinKey) == nil
            ? 0
            : UserDefaults.standard.integer(forKey: autoLockMinKey)
        self.isUnlocked = !enabled
        VaultStoreEngine.shared.isVaultLockedCheck = { [weak self] in
            guard let self = self else { return false }
            return self.isLockEnabled && !self.isUnlocked
        }
    }

    var biometryDisplayName: String {
        let ctx = LAContext()
        var err: NSError?
        if ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) {
            if ctx.biometryType == .touchID { return "触控 ID" }
            if ctx.biometryType == .opticID { return "Optic ID" }
        }
        return "系统登录密码"
    }

    func authenticateIfNeeded(reason: String, completion: @escaping (Bool) -> Void) {
        if !isLockEnabled || isUnlocked {
            completion(true)
            return
        }

        let ctx = LAContext()
        ctx.localizedFallbackTitle = "使用系统密码"
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            DispatchQueue.main.async { completion(false) }
            return
        }

        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { [weak self] success, _ in
            DispatchQueue.main.async {
                if success {
                    self?.isUnlocked = true
                    self?.cancelIdleTimer()
                }
                completion(success)
            }
        }
    }

    /// 切换锁开关时做一次身份校验（关闭锁前必须通过验证，防止他人直接关锁）
    func setLockEnabledWithVerification(_ wantEnable: Bool, completion: @escaping (Bool) -> Void) {
        if wantEnable {
            let ctx = LAContext()
            var err: NSError?
            guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "验证身份以开启 Vault 保险库隐私锁") { [weak self] ok, _ in
                DispatchQueue.main.async {
                    if ok {
                        self?.isLockEnabled = true
                        self?.isUnlocked = true
                    }
                    completion(ok)
                }
            }
        } else {
            let ctx = LAContext()
            ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "验证身份以关闭 Vault 保险库隐私锁") { [weak self] ok, _ in
                DispatchQueue.main.async {
                    if ok {
                        self?.isLockEnabled = false
                    }
                    completion(ok)
                }
            }
        }
    }

    func lockNow() {
        guard isLockEnabled else { return }
        cancelIdleTimer()
        DispatchQueue.main.async {
            self.isUnlocked = false
            NotificationCenter.default.post(name: Self.didLockNotification, object: nil)
        }
    }

    func handleVaultWindowsAllClosed() {
        guard isLockEnabled else { return }
        cancelIdleTimer()
        if autoLockMinutes <= 0 {
            DispatchQueue.main.async {
                self.isUnlocked = false
            }
        } else {
            let delay = TimeInterval(autoLockMinutes * 60)
            DispatchQueue.main.async { [weak self] in
                self?.idleLockTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
                    self?.isUnlocked = false
                }
            }
        }
    }

    private func cancelIdleTimer() {
        idleLockTimer?.invalidate()
        idleLockTimer = nil
    }
}
