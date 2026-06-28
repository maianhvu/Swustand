import SwiftDiagnostics

/// Compile-time diagnostics emitted by `@Store`.
enum SwustandDiagnostic: DiagnosticMessage {
    case parameterizedInit
    case undefaultedState(name: String)
    case persistMissingStore
    case persistMissingCodable
    case persistUserInit
    case undoableMissingStore
    case undoableUserInit
    case logMissingStore
    case logUserInit

    var message: String {
        switch self {
        case .parameterizedInit:
            return "@Store types must be constructible with no arguments; remove the parameters from this initializer"
        case .undefaultedState(let name):
            return "state property '\(name)' needs a default value, or add a parameterless init()"
        case .persistMissingStore:
            return "@Persist requires @Store on the same type; add @Store"
        case .persistMissingCodable:
            return "@Persist requires the store to conform to Codable; add ': Codable'"
        case .persistUserInit:
            return "@Persist relies on the generated initializer; remove this custom init()"
        case .undoableMissingStore:
            return "@Undoable requires @Store on the same type; add @Store"
        case .undoableUserInit:
            return "@Undoable relies on the generated initializer; remove this custom init()"
        case .logMissingStore:
            return "@Log requires @Store on the same type; add @Store"
        case .logUserInit:
            return "@Log relies on the generated initializer; remove this custom init()"
        }
    }

    var severity: DiagnosticSeverity { .error }

    var diagnosticID: MessageID {
        switch self {
        case .parameterizedInit: return MessageID(domain: "Swustand", id: "parameterizedInit")
        case .undefaultedState: return MessageID(domain: "Swustand", id: "undefaultedState")
        case .persistMissingStore: return MessageID(domain: "Swustand", id: "persistMissingStore")
        case .persistMissingCodable: return MessageID(domain: "Swustand", id: "persistMissingCodable")
        case .persistUserInit: return MessageID(domain: "Swustand", id: "persistUserInit")
        case .undoableMissingStore: return MessageID(domain: "Swustand", id: "undoableMissingStore")
        case .undoableUserInit: return MessageID(domain: "Swustand", id: "undoableUserInit")
        case .logMissingStore: return MessageID(domain: "Swustand", id: "logMissingStore")
        case .logUserInit: return MessageID(domain: "Swustand", id: "logUserInit")
        }
    }
}
