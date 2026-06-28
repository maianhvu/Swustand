import SwiftSyntax
import SwiftSyntaxMacros
import SwiftDiagnostics

/// `@Undoable` — adds undo/redo history to a `@Store`.
///
/// Struct-level `@Undoable` or `@Undoable(limit: N)` enables tracking for all state fields.
/// Field-level `@UndoLimit(N)`, `@UndoLimit(.never)`, or `@UndoLimit(.unbounded)` override
/// per-field retention.
public struct UndoableMacro: MemberMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        var hadError = false
        if !StoreMacro.attributeNames(declaration.attributes).contains("Store") {
            context.diagnose(Diagnostic(node: node, message: SwustandDiagnostic.undoableMissingStore))
            hadError = true
        }
        if declaration.memberBlock.members.contains(where: { $0.decl.is(InitializerDeclSyntax.self) }) {
            if let initDecl = declaration.memberBlock.members.compactMap({ $0.decl.as(InitializerDeclSyntax.self) }).first {
                context.diagnose(Diagnostic(node: initDecl.initKeyword, message: SwustandDiagnostic.undoableUserInit))
            }
            hadError = true
        }
        if hadError { return [] }

        let access = StoreMacro.accessPrefix(declaration)
        let state = StoreMacro.classify(declaration).state
        let storeLimit = parseStoreLimit(node)
        let fieldLimits = fieldLimitMap(declaration)
        let stateNames = Set(state.map(\.name))
        let tracked = stateNames.filter { key in
            guard let limit = fieldLimits[key] else { return true }
            return limit != 0
        }

        let limitsLiteral = limitsDictionaryLiteral(fieldLimits)
        let trackedLiteral = tracked.sorted().map { "\"\($0)\"" }.joined(separator: ", ")
        let storeLimitLiteral = storeLimit.map { "\($0)" } ?? "nil"

        return [
            """
            \(raw: access)func undo() {
                _storage.undo?.undo(_storage)
            }
            """,
            """
            \(raw: access)func redo() {
                _storage.undo?.redo(_storage)
            }
            """,
            """
            \(raw: access)func clearHistory() {
                _storage.undo?.clear()
            }
            """,
            """
            \(raw: access)var canUndo: Bool {
                _storage.undo?.canUndo ?? false
            }
            """,
            """
            \(raw: access)var canRedo: Bool {
                _storage.undo?.canRedo ?? false
            }
            """,
            """
            func _swustandStartUndo() {
                let box = UndoBox(
                    limits: \(raw: limitsLiteral),
                    storeLimit: \(raw: storeLimitLiteral),
                    trackedKeys: [\(raw: trackedLiteral)]
                )
                _storage.undo = box
            }
            """,
        ]
    }
}

// MARK: - Helpers

extension UndoableMacro {
    static func parseStoreLimit(_ node: AttributeSyntax) -> Int? {
        guard let list = node.arguments?.as(LabeledExprListSyntax.self) else { return nil }
        for arg in list where arg.label?.text == "limit" {
            let expr = arg.expression.trimmedDescription
            if expr == "nil" { return nil }
            return Int(expr)
        }
        return nil
    }

    static func fieldLimitMap(_ declaration: some DeclGroupSyntax) -> [String: Int?] {
        var limits: [String: Int?] = [:]
        for member in declaration.memberBlock.members {
            guard let varDecl = member.decl.as(VariableDeclSyntax.self),
                  StoreMacro.isStoredState(varDecl) else { continue }
            guard let limitNode = varDecl.attributes.compactMap({ $0.as(AttributeSyntax.self) })
                .first(where: { $0.attributeName.as(IdentifierTypeSyntax.self)?.name.text == "UndoLimit" })
            else { continue }
            guard let name = varDecl.bindings.first?.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
            else { continue }
            limits[name] = parseUndoLimit(limitNode)
        }
        return limits
    }

    /// `0` = never; `nil` = unbounded; positive = per-field cap.
    static func parseUndoLimit(_ node: AttributeSyntax) -> Int? {
        guard let list = node.arguments?.as(LabeledExprListSyntax.self),
              let arg = list.first?.expression
        else { return nil }

        if let member = arg.as(MemberAccessExprSyntax.self) {
            switch member.declName.baseName.text {
            case "never": return 0
            case "unbounded": return nil
            default: return nil
            }
        }

        if let literal = arg.as(IntegerLiteralExprSyntax.self)?.literal.text {
            return Int(literal)
        }

        let desc = arg.trimmedDescription
        if desc.hasSuffix(".never") || desc == "never" { return 0 }
        if desc.hasSuffix(".unbounded") || desc == "unbounded" { return nil }
        return Int(desc)
    }

    static func limitsDictionaryLiteral(_ limits: [String: Int?]) -> String {
        guard !limits.isEmpty else { return "[:]" }
        let entries = limits.sorted(by: { $0.key < $1.key }).map { key, value -> String in
            let valueLiteral = value.map { "\($0)" } ?? "nil"
            return "\"\(key)\": \(valueLiteral)"
        }
        return "[\(entries.joined(separator: ", "))]"
    }
}
