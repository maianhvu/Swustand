import SwiftSyntax
import SwiftSyntaxMacros

/// `@_SwustandAction` — wraps an action method's body in a store transaction so the whole
/// mutation is atomic and emits a single coalesced change notification.
///
/// A method returning `Partial` evaluates the original body, applies the resulting partial
/// to the store, and returns it; any other method just runs its body inside the transaction.
/// When `log: true`, the transaction includes action metadata for `@Log` stores.
public struct ActionMacro: BodyMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingBodyFor declaration: some DeclSyntaxProtocol & WithOptionalCodeBlockSyntax,
        in context: some MacroExpansionContext
    ) throws -> [CodeBlockItemSyntax] {
        let statements = declaration.body?.statements ?? []
        let returnType = declaration.as(FunctionDeclSyntax.self)?
            .signature.returnClause?.type.trimmedDescription
        let log = parseLogFlag(node)
        let actionName = declaration.as(FunctionDeclSyntax.self)?.name.text ?? "action"

        func body(indent: String) -> String {
            statements.map(\.trimmedDescription).joined(separator: "\n" + indent)
        }

        let transactionPrefix: String
        if log {
            transactionPrefix = "_storage.transaction(action: \"\(actionName)\", file: #fileID, function: #function, line: #line)"
        } else {
            transactionPrefix = "_storage.transaction"
        }

        if returnType == "Partial" {
            return [
                """
                \(raw: transactionPrefix) {
                    let _swustandPartial: Partial = {
                        \(raw: body(indent: "        "))
                    }()
                    _swustandPartial._apply(to: self)
                    return _swustandPartial
                }
                """
            ]
        }

        return [
            """
            \(raw: transactionPrefix) {
                \(raw: body(indent: "    "))
            }
            """
        ]
    }

    static func parseLogFlag(_ node: AttributeSyntax) -> Bool {
        guard let list = node.arguments?.as(LabeledExprListSyntax.self) else { return false }
        for arg in list where arg.label?.text == "log" {
            return arg.expression.trimmedDescription == "true"
        }
        return false
    }
}
