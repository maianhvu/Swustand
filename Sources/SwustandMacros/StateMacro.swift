import SwiftSyntax
import SwiftSyntaxMacros
import SwiftDiagnostics

/// `@_SwustandState` — converts a stored state property into a reference-backed computed
/// property over the store's `_storage`. The `init` accessor consumes the property's
/// initializer so `var count: Int = 0` keeps its default while being backed by `_storage`.
public struct StateMacro: AccessorMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        guard
            let varDecl = declaration.as(VariableDeclSyntax.self),
            let binding = varDecl.bindings.first,
            let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
        else {
            return []
        }

        return [
            """
            @storageRestrictions(accesses: _storage)
            init(initialValue) {
                _storage.initialize("\(raw: name)", initialValue)
            }
            """,
            """
            get {
                _storage.read("\(raw: name)")
            }
            """,
            """
            nonmutating set {
                _storage.write("\(raw: name)", newValue)
            }
            """,
        ]
    }
}
