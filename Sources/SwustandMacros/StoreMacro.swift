import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros
import SwiftDiagnostics

/// `@Store` — turns a plain struct into a thread-safe, observable store.
///
/// Three roles:
/// - `memberAttribute`: tag each state property with `@_SwustandState` and each action
///   method with `@_SwustandAction`.
/// - `member`: synthesize the backing `_storage` and (when needed) `init()`.
/// - `extension`: conform to `SwustandStore` and `Sendable`.
public struct StoreMacro {}

// MARK: - Mode

extension StoreMacro {
    enum Mode { case auto, singleton, instantiated }

    static func mode(from node: AttributeSyntax) -> Mode {
        guard
            let arg = node.arguments?.as(LabeledExprListSyntax.self)?.first?.expression,
            let member = arg.as(MemberAccessExprSyntax.self)
        else { return .auto }
        switch member.declName.baseName.text {
        case "singleton": return .singleton
        case "instantiated": return .instantiated
        default: return .auto
        }
    }

    /// The store's declared access level (as a trailing-spaced prefix), propagated to all
    /// generated members so `Selectors`/`Partial`/etc. match the store's visibility.
    static func accessPrefix(_ declaration: some DeclGroupSyntax) -> String {
        for mod in declaration.modifiers {
            switch mod.name.tokenKind {
            case .keyword(.public), .keyword(.open): return "public "
            case .keyword(.package): return "package "
            case .keyword(.fileprivate): return "fileprivate "
            case .keyword(.private): return "private "
            case .keyword(.internal): return "internal "
            default: continue
            }
        }
        return ""
    }

    /// Names of the simple attributes on a declaration (e.g. `["Persist", "Store"]`).
    static func attributeNames(_ attributes: AttributeListSyntax) -> [String] {
        attributes.compactMap {
            $0.as(AttributeSyntax.self)?.attributeName.as(IdentifierTypeSyntax.self)?.name.text
        }
    }

    /// Whether the struct is also annotated `@Persist`.
    static func hasPersist(_ declaration: some DeclGroupSyntax) -> Bool {
        attributeNames(declaration.attributes).contains("Persist")
    }

    /// Whether the struct is also annotated `@Undoable`.
    static func hasUndoable(_ declaration: some DeclGroupSyntax) -> Bool {
        attributeNames(declaration.attributes).contains("Undoable")
    }

    /// Whether the struct is also annotated `@Log`.
    static func hasLog(_ declaration: some DeclGroupSyntax) -> Bool {
        attributeNames(declaration.attributes).contains("Log")
    }

    /// Whether a state property is marked `@Transient` (excluded from persistence).
    static func isTransient(_ varDecl: VariableDeclSyntax) -> Bool {
        attributeNames(varDecl.attributes).contains("Transient")
    }

    /// Whether the store is a singleton (explicit, or auto: all-defaulted + no custom init).
    static func isSingleton(node: AttributeSyntax, declaration: some DeclGroupSyntax) -> Bool {
        switch mode(from: node) {
        case .singleton: return true
        case .instantiated: return false
        case .auto:
            let hasUserInit = declaration.memberBlock.members.contains { $0.decl.is(InitializerDeclSyntax.self) }
            let allDefaulted = declaration.memberBlock.members
                .compactMap { $0.decl.as(VariableDeclSyntax.self) }
                .filter { isStoredState($0) }
                .allSatisfy { $0.bindings.allSatisfy { $0.initializer != nil } }
            return !hasUserInit && allDefaulted
        }
    }
}

// MARK: - Member classification

extension StoreMacro {
    /// A stored `var` with no accessor block — i.e. mutable state (not computed, not `let`).
    static func isStoredState(_ varDecl: VariableDeclSyntax) -> Bool {
        guard varDecl.bindingSpecifier.tokenKind == .keyword(.var) else { return false }
        if varDecl.modifiers.contains(where: { $0.name.tokenKind == .keyword(.static) }) { return false }
        // Computed properties (and get/set) carry an accessor block with a getter.
        for binding in varDecl.bindings {
            if let accessors = binding.accessorBlock {
                // willSet/didSet observers keep the property stored; a getter makes it computed.
                if case .accessors(let list) = accessors.accessors {
                    let hasGetter = list.contains { acc in
                        acc.accessorSpecifier.tokenKind == .keyword(.get)
                    }
                    if hasGetter { return false }
                } else {
                    return false   // `{ expr }` shorthand getter ⇒ computed
                }
            }
        }
        return true
    }

    /// A method that mutates state: returns `Void` or `Partial`.
    static func isAction(_ funcDecl: FunctionDeclSyntax) -> Bool {
        // Persistence lifecycle hooks are not actions.
        if funcDecl.name.text == "onRehydrate" || funcDecl.name.text == "migrate" { return false }
        if funcDecl.modifiers.contains(where: { $0.name.tokenKind == .keyword(.static) }) { return false }
        guard let returnType = funcDecl.signature.returnClause?.type else { return true } // Void
        return returnType.trimmedDescription == "Partial"
    }

    /// A read-only computed property (getter, not static, not a state property).
    static func isComputed(_ varDecl: VariableDeclSyntax) -> Bool {
        if varDecl.modifiers.contains(where: { $0.name.tokenKind == .keyword(.static) }) { return false }
        guard let binding = varDecl.bindings.first, let accessors = binding.accessorBlock else { return false }
        if case .getter = accessors.accessors { return true }
        if case .accessors(let list) = accessors.accessors {
            return list.contains { $0.accessorSpecifier.tokenKind == .keyword(.get) }
        }
        return false
    }

    struct Member { let name: String; let type: String }

    /// Extracts state properties, computed properties, and actions from the store body.
    static func classify(_ declaration: some DeclGroupSyntax) -> (state: [Member], computed: [Member], actions: [Member]) {
        var state: [Member] = [], computed: [Member] = [], actions: [Member] = []
        for member in declaration.memberBlock.members {
            if let varDecl = member.decl.as(VariableDeclSyntax.self) {
                guard let binding = varDecl.bindings.first,
                      let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text,
                      let type = binding.typeAnnotation?.type.trimmedDescription
                else { continue }
                if isStoredState(varDecl) { state.append(Member(name: name, type: type)) }
                else if isComputed(varDecl) { computed.append(Member(name: name, type: type)) }
            } else if let funcDecl = member.decl.as(FunctionDeclSyntax.self), isAction(funcDecl) {
                let params = funcDecl.signature.parameterClause.parameters.map { $0.type.trimmedDescription }
                let ret = funcDecl.signature.returnClause?.type.trimmedDescription ?? "Void"
                let fnType = "(\(params.joined(separator: ", "))) -> \(ret)"
                actions.append(Member(name: funcDecl.name.text, type: fnType))
            }
        }
        return (state, computed, actions)
    }

    /// Names of state properties marked `@Transient`.
    static func transientStateNames(_ declaration: some DeclGroupSyntax) -> Set<String> {
        var names: Set<String> = []
        for member in declaration.memberBlock.members {
            guard let varDecl = member.decl.as(VariableDeclSyntax.self),
                  isStoredState(varDecl), isTransient(varDecl) else { continue }
            for binding in varDecl.bindings {
                if let n = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text { names.insert(n) }
            }
        }
        return names
    }
}

// MARK: - memberAttribute: tag members

extension StoreMacro: MemberAttributeMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        if let varDecl = member.as(VariableDeclSyntax.self), isStoredState(varDecl) {
            return ["@_SwustandState"]
        }
        if let funcDecl = member.as(FunctionDeclSyntax.self), isAction(funcDecl) {
            return hasLog(declaration) ? ["@_SwustandAction(log: true)"] : ["@_SwustandAction"]
        }
        return []
    }
}

// MARK: - member: storage + init

extension StoreMacro: MemberMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let root = declaration.asProtocol(NamedDeclSyntax.self)?.name.trimmedDescription ?? "Self"
        let (state, computed, actions) = classify(declaration)

        let hasUserInit = declaration.memberBlock.members.contains { $0.decl.is(InitializerDeclSyntax.self) }

        // Validation: the store must be constructible with zero arguments.
        var hadError = false
        for member in declaration.memberBlock.members {
            if let initDecl = member.decl.as(InitializerDeclSyntax.self),
               !initDecl.signature.parameterClause.parameters.isEmpty {
                context.diagnose(Diagnostic(node: initDecl.initKeyword, message: SwustandDiagnostic.parameterizedInit))
                hadError = true
            }
        }
        if !hasUserInit {
            for varDecl in declaration.memberBlock.members.compactMap({ $0.decl.as(VariableDeclSyntax.self) }) where isStoredState(varDecl) {
                for binding in varDecl.bindings where binding.initializer == nil {
                    let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text ?? "?"
                    context.diagnose(Diagnostic(node: varDecl.bindingSpecifier, message: SwustandDiagnostic.undefaultedState(name: name)))
                    hadError = true
                }
            }
        }
        if hadError { return [] }

        let access = accessPrefix(declaration)
        let persist = hasPersist(declaration)
        let undoable = hasUndoable(declaration)
        let log = hasLog(declaration)

        var members: [DeclSyntax] = [
            "\(raw: access)let _storage = StoreStorage()"
        ]
        if !hasUserInit {
            var hooks: [String] = []
            if persist { hooks.append("_swustandStartPersistence()") }
            if undoable { hooks.append("_swustandStartUndo()") }
            if log { hooks.append("_swustandStartLog()") }
            if hooks.isEmpty {
                members.append("\(raw: access)init() {}")
            } else {
                members.append("""
                \(raw: access)init() {
                    \(raw: hooks.joined(separator: "\n    "))
                }
                """)
            }
            if persist {
                members.append("\(raw: access)init(_swustandDecoding _: Void) {}")
            }
        }

        if isSingleton(node: node, declaration: declaration) {
            members.append("\(raw: access)static let shared = \(raw: root)()")
        }

        // Selectors namespace: one StoreSelector per state / computed / action member.
        var selectorLines: [String] = []
        for s in state {
            selectorLines.append(#"\#(access)static let \#(s.name) = StoreSelector<\#(root), \#(s.type)>(name: "\#(s.name)", keys: ["\#(s.name)"]) { $0.\#(s.name) }"#)
        }
        for c in computed {
            selectorLines.append(#"\#(access)static let \#(c.name) = StoreSelector<\#(root), \#(c.type)>(name: "\#(c.name)", keys: nil) { $0.\#(c.name) }"#)
        }
        for a in actions {
            selectorLines.append(#"\#(access)static let \#(a.name) = StoreSelector<\#(root), \#(a.type)>(name: "\#(a.name)", keys: []) { $0.\#(a.name) }"#)
        }
        members.append("""
        \(raw: access)enum Selectors {
            \(raw: selectorLines.joined(separator: "\n    "))
        }
        """)

        // Partial: optional mirror of state, applied field-by-field. Under @Persist it (or a
        // separate PersistedPartial excluding @Transient fields) gains Codable.
        func partialStruct(_ name: String, conformance: String, _ members: [Member]) -> String {
            let fields = members.map { "\(access)var \($0.name): \($0.type)? = nil" }.joined(separator: "\n    ")
            let initParams = members.map { "\($0.name): \($0.type)? = nil" }.joined(separator: ", ")
            let initAssigns = members.map { "self.\($0.name) = \($0.name)" }.joined(separator: "\n        ")
            let applyLines = members.map { "if let \($0.name) { store.\($0.name) = \($0.name) }" }.joined(separator: "\n        ")
            return """
            \(access)struct \(name)\(conformance) {
                \(fields)
                \(access)init(\(initParams)) {
                    \(initAssigns)
                }
                \(access)func _apply(to store: \(root)) {
                    \(applyLines)
                }
            }
            """
        }

        if persist {
            let transient = transientStateNames(declaration)
            let persisted = state.filter { !transient.contains($0.name) }
            if transient.isEmpty {
                // All state is persisted ⇒ Partial itself is Codable; PersistedPartial aliases it.
                members.append("\(raw: partialStruct("Partial", conformance: ": Codable", state))")
                members.append("\(raw: access)typealias PersistedPartial = Partial")
            } else {
                // Some state is transient ⇒ Partial mirrors all state (no Codable), and a
                // separate Codable PersistedPartial mirrors only the persisted subset.
                members.append("\(raw: partialStruct("Partial", conformance: "", state))")
                members.append("\(raw: partialStruct("PersistedPartial", conformance: ": Codable", persisted))")
            }
        } else {
            members.append("\(raw: partialStruct("Partial", conformance: "", state))")
        }

        return members
    }
}

// MARK: - extension: conformance

extension StoreMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        let conformance = isSingleton(node: node, declaration: declaration)
            ? "SwustandStore, SingletonStore"
            : "SwustandStore"
        let ext = try ExtensionDeclSyntax("extension \(type.trimmed): \(raw: conformance) {}")
        return [ext]
    }
}
