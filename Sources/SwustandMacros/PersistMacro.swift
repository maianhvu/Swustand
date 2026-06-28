import SwiftSyntax
import SwiftSyntaxMacros
import SwiftDiagnostics

/// `@Persist` — adds Codable + async persistence to a `@Store`.
///
/// Generates the store's `Codable` witnesses (excluding `@Transient` state), an async
/// `restore()`, and `_swustandStartPersistence()` (called from the `@Store`-generated init).
/// Saves are coalesced through the store's change subscription; the save closure captures
/// storage weakly and never captures `self`, so it cannot retain-cycle the store.
public struct PersistMacro: MemberMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        let root = declaration.asProtocol(NamedDeclSyntax.self)?.name.trimmedDescription ?? "Self"

        // MARK: Validation
        var hadError = false
        if !StoreMacro.attributeNames(declaration.attributes).contains("Store") {
            context.diagnose(Diagnostic(node: node, message: SwustandDiagnostic.persistMissingStore))
            hadError = true
        }
        if !declaresCodable(declaration) {
            context.diagnose(Diagnostic(node: node, message: SwustandDiagnostic.persistMissingCodable))
            hadError = true
        }
        if let initDecl = declaration.memberBlock.members.compactMap({ $0.decl.as(InitializerDeclSyntax.self) }).first {
            context.diagnose(Diagnostic(node: initDecl.initKeyword, message: SwustandDiagnostic.persistUserInit))
            hadError = true
        }
        if hadError { return [] }

        // MARK: Inputs
        let access = StoreMacro.accessPrefix(declaration)
        let state = StoreMacro.classify(declaration).state
        let transient = StoreMacro.transientStateNames(declaration)
        let persisted = state.filter { !transient.contains($0.name) }

        let args = parseArgs(node)
        let keyExpr = args.key ?? "\"\(root)\""
        let versionExpr = args.version ?? "0"
        let persisterExpr = args.using ?? "UserDefaultsPersister()"

        let funcNames = declaration.memberBlock.members.compactMap { $0.decl.as(FunctionDeclSyntax.self)?.name.text }
        let hasMigrate = funcNames.contains("migrate")
        let hasOnRehydrate = funcNames.contains("onRehydrate")

        var members: [DeclSyntax] = []

        // MARK: CodingKeys (non-transient only)
        if persisted.isEmpty {
            members.append("enum CodingKeys: String, CodingKey {}")
        } else {
            let cases = persisted.map(\.name).joined(separator: ", ")
            members.append("enum CodingKeys: String, CodingKey {\n    case \(raw: cases)\n}")
        }

        // MARK: init(from:) — delegates to the non-bootstrapping init, then overrides decoded keys
        let decodeLines = persisted
            .map { "self.\($0.name) = try _swustandContainer.decode(\($0.type).self, forKey: .\($0.name))" }
            .joined(separator: "\n        ")
        members.append("""
        \(raw: access)init(from decoder: any Decoder) throws {
            self.init(_swustandDecoding: ())
            let _swustandContainer = try decoder.container(keyedBy: CodingKeys.self)
            \(raw: decodeLines)
        }
        """)

        // MARK: encode(to:)
        let encodeLines = persisted
            .map { "try _swustandContainer.encode(\($0.name), forKey: .\($0.name))" }
            .joined(separator: "\n        ")
        members.append("""
        \(raw: access)func encode(to encoder: any Encoder) throws {
            var _swustandContainer = encoder.container(keyedBy: CodingKeys.self)
            \(raw: encodeLines)
        }
        """)

        // MARK: restore()
        let migrateClosure = hasMigrate ? "{ \(root).migrate($0, from: $1) }" : "{ _, _ in nil }"
        let applyLines = persisted
            .map { "self.\($0.name) = _swustandDecoded.\($0.name)" }
            .joined(separator: "\n            ")
        let onRehydrateCall = hasOnRehydrate ? "\n        self.onRehydrate()" : ""
        members.append("""
        \(raw: access)func restore() async {
            guard let _swustandBox = _storage.persistence else {
                return
            }
            guard let _swustandRaw = await _swustandBox.persister.load(forKey: _swustandBox.key) else {
                return
            }
            guard let _swustandPayload = _swustandDecodePayload(_swustandRaw, version: _swustandBox.version, migrate: \(raw: migrateClosure)) else {
                return
            }
            guard let _swustandDecoded = _swustandDecode(Self.self, from: _swustandPayload) else {
                return
            }
            _storage.transaction {
                \(raw: applyLines)
            }\(raw: onRehydrateCall)
        }
        """)

        // MARK: _swustandStartPersistence() — cycle-safe save subscription + optional auto-hydrate
        let keysSet = persisted.map { "\"\($0.name)\"" }.joined(separator: ", ")
        let snapFields = persisted.map { "var \($0.name): \($0.type)" }.joined(separator: "; ")
        let snapInit = persisted.map { "\($0.name): _swustandStorageRef.read(\"\($0.name)\")" }.joined(separator: ", ")
        let autoRestore = args.skipHydration ? "" : "\n    Task {\n        await self.restore()\n    }"
        members.append("""
        func _swustandStartPersistence() {
            let _swustandBox = PersistenceBox(persister: \(raw: persisterExpr), key: \(raw: keyExpr), version: \(raw: versionExpr))
            _storage.persistence = _swustandBox
            let _swustandStorageRef = _storage
            _swustandBox.subscription = _storage.subscribe(keys: [\(raw: keysSet)]) { [weak _swustandStorageRef] in
                guard let _swustandStorageRef else {
                    return
                }
                struct _Snapshot: Encodable {
                    \(raw: snapFields)
                }
                let _swustandSnap = _Snapshot(\(raw: snapInit))
                guard let _swustandData = _swustandEncodeEnvelope(_swustandSnap, version: _swustandBox.version) else {
                    return
                }
                Task { [_swustandBox] in
                    await _swustandBox.persister.save(_swustandData, forKey: _swustandBox.key)
                }
            }\(raw: autoRestore)
        }
        """)

        return members
    }
}

// MARK: - Helpers

extension PersistMacro {
    static func declaresCodable(_ declaration: some DeclGroupSyntax) -> Bool {
        guard let inheritance = declaration.inheritanceClause else { return false }
        let names = inheritance.inheritedTypes.compactMap {
            $0.type.as(IdentifierTypeSyntax.self)?.name.text
        }
        if names.contains("Codable") { return true }
        return names.contains("Encodable") && names.contains("Decodable")
    }

    struct Args {
        var key: String?
        var version: String?
        var using: String?
        var skipHydration: Bool
    }

    static func parseArgs(_ node: AttributeSyntax) -> Args {
        var args = Args(key: nil, version: nil, using: nil, skipHydration: false)
        guard let list = node.arguments?.as(LabeledExprListSyntax.self) else { return args }
        for arg in list {
            let expr = arg.expression.trimmedDescription
            switch arg.label?.text {
            case "key": args.key = expr
            case "version": args.version = expr
            case "using": args.using = expr
            case "skipHydration": args.skipHydration = (expr == "true")
            default: break
            }
        }
        return args
    }
}
