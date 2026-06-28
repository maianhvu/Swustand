import SwiftSyntax
import SwiftSyntaxMacros

/// `@UndoLimit` — peer-only field marker read by `@Undoable` when building per-key limits.
public struct UndoLimitMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
    }
}
