import SwiftSyntax
import SwiftSyntaxMacros

/// `@Transient` — marker only. Emits nothing; `@Store` and `@Persist` detect it on the
/// attribute list to exclude the property from persistence (it rehydrates to its default).
public struct TransientMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
    }
}
