import Foundation
import ServiceManagement

enum LoginItemStatusDescription {
    case enabled
    case disabled
    case requiresApproval
    case unsupported
}

final class LoginItemManager {
    var isEnabled: Bool {
        statusDescription == .enabled
    }

    var statusDescription: LoginItemStatusDescription {
        if #available(macOS 13.0, *) {
            switch SMAppService.mainApp.status {
            case .enabled:
                return .enabled
            case .requiresApproval:
                return .requiresApproval
            case .notRegistered, .notFound:
                return .disabled
            @unknown default:
                return .disabled
            }
        }
        return .unsupported
    }

    func enable() throws {
        if #available(macOS 13.0, *) {
            guard SMAppService.mainApp.status != .enabled else { return }
            try SMAppService.mainApp.register()
        }
    }

    func disable() throws {
        if #available(macOS 13.0, *) {
            guard SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval else { return }
            try SMAppService.mainApp.unregister()
        }
    }
}
