import Foundation
import LocalAuthentication

/// Bloqueio com Face ID / Touch ID / código do iPhone.
@MainActor
final class AppLock: ObservableObject {
    @Published var isLocked: Bool

    init() {
        isLocked = UserDefaults.standard.bool(forKey: PrefKey.lockEnabled)
    }

    var biometryName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return "código do iPhone"
        }
    }

    func lockIfEnabled() {
        if UserDefaults.standard.bool(forKey: PrefKey.lockEnabled) { isLocked = true }
    }

    func unlock() async {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            isLocked = false
            return
        }
        do {
            let success = try await context.evaluatePolicy(.deviceOwnerAuthentication,
                                                           localizedReason: "Desbloquear o Grana IA")
            if success { isLocked = false }
        } catch {
            // Usuário cancelou; continua bloqueado.
        }
    }
}
