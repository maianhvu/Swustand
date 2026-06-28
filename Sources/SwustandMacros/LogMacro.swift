import SwiftSyntax
import SwiftSyntaxMacros
import SwiftDiagnostics

/// `@Log` — logs every committed state change for a `@Store`.
public struct LogMacro: MemberMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        var hadError = false
        if !StoreMacro.attributeNames(declaration.attributes).contains("Store") {
            context.diagnose(Diagnostic(node: node, message: SwustandDiagnostic.logMissingStore))
            hadError = true
        }
        if let initDecl = declaration.memberBlock.members.compactMap({ $0.decl.as(InitializerDeclSyntax.self) }).first {
            context.diagnose(Diagnostic(node: initDecl.initKeyword, message: SwustandDiagnostic.logUserInit))
            hadError = true
        }
        if hadError { return [] }

        let root = declaration.asProtocol(NamedDeclSyntax.self)?.name.trimmedDescription ?? "Self"
        let args = parseArgs(node)
        let labelExpr = args.label ?? "\"\(root)\""
        let loggerExpr = args.using ?? "ConsoleLogger()"

        return [
            """
            func _swustandStartLog() {
                _storage.logger = LogBox(label: \(raw: labelExpr), logger: \(raw: loggerExpr))
            }
            """,
        ]
    }
}

extension LogMacro {
    struct Args {
        var label: String?
        var using: String?
    }

    static func parseArgs(_ node: AttributeSyntax) -> Args {
        var args = Args(label: nil, using: nil)
        guard let list = node.arguments?.as(LabeledExprListSyntax.self) else { return args }
        for arg in list {
            let expr = arg.expression.trimmedDescription
            switch arg.label?.text {
            case "label": args.label = expr
            case "using": args.using = expr
            default: break
            }
        }
        return args
    }
}
