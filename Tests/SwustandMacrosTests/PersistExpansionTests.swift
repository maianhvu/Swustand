import XCTest
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import SwustandMacros

private let macros: [String: Macro.Type] = [
    "Store": StoreMacro.self,
    "_SwustandState": StateMacro.self,
    "_SwustandAction": ActionMacro.self,
    "Transient": TransientMacro.self,
    "Persist": PersistMacro.self,
]

final class PersistExpansionTests: XCTestCase {
    func testFullPersistExpansion() {
        assertMacroExpansion(
            """
            @Persist(version: 1)
            @Store(.instantiated)
            struct Prefs: Codable {
                var name: String = ""
                @Transient var draft: String = ""
                func setName(_ s: String) { name = s }
            }
            """,
            expandedSource: """
            struct Prefs: Codable {
                var name: String {
                    @storageRestrictions(accesses: _storage)
                    init(initialValue) {
                        _storage.initialize("name", initialValue)
                    }
                    get {
                        _storage.read("name")
                    }
                    nonmutating set {
                        _storage.write("name", newValue)
                    }
                }
                var draft: String {
                    @storageRestrictions(accesses: _storage)
                    init(initialValue) {
                        _storage.initialize("draft", initialValue)
                    }
                    get {
                        _storage.read("draft")
                    }
                    nonmutating set {
                        _storage.write("draft", newValue)
                    }
                }
                func setName(_ s: String) {
                    _storage.transaction {
                        name = s
                    }
                }

                enum CodingKeys: String, CodingKey {
                    case name
                }

                init(from decoder: any Decoder) throws {
                    self.init(_swustandDecoding: ())
                    let _swustandContainer = try decoder.container(keyedBy: CodingKeys.self)
                    self.name = try _swustandContainer.decode(String.self, forKey: .name)
                }

                func encode(to encoder: any Encoder) throws {
                    var _swustandContainer = encoder.container(keyedBy: CodingKeys.self)
                    try _swustandContainer.encode(name, forKey: .name)
                }

                func restore() async {
                    guard let _swustandBox = _storage.persistence else {
                        return
                    }
                    guard let _swustandRaw = await _swustandBox.persister.load(forKey: _swustandBox.key) else {
                        return
                    }
                    guard let _swustandPayload = _swustandDecodePayload(_swustandRaw, version: _swustandBox.version, migrate: { _, _ in
                            nil
                        }) else {
                        return
                    }
                    guard let _swustandDecoded = _swustandDecode(Self.self, from: _swustandPayload) else {
                        return
                    }
                    _storage.transaction {
                        self.name = _swustandDecoded.name
                    }
                }

                func _swustandStartPersistence() {
                    let _swustandBox = PersistenceBox(persister: UserDefaultsPersister(), key: "Prefs", version: 1)
                    _storage.persistence = _swustandBox
                    let _swustandStorageRef = _storage
                    _swustandBox.subscription = _storage.subscribe(keys: ["name"]) { [weak _swustandStorageRef] in
                        guard let _swustandStorageRef else {
                            return
                        }
                        struct _Snapshot: Encodable {
                            var name: String
                        }
                        let _swustandSnap = _Snapshot(name: _swustandStorageRef.read("name"))
                        guard let _swustandData = _swustandEncodeEnvelope(_swustandSnap, version: _swustandBox.version) else {
                            return
                        }
                        Task { [_swustandBox] in
                            await _swustandBox.persister.save(_swustandData, forKey: _swustandBox.key)
                        }
                    }
                    Task {
                        await self.restore()
                    }
                }

                let _storage = StoreStorage()

                init() {
                    _swustandStartPersistence()
                }

                init(_swustandDecoding _: Void) {
                }

                enum Selectors {
                    static let name = StoreSelector<Prefs, String>(name: "name", keys: ["name"]) {
                        $0.name
                    }
                    static let draft = StoreSelector<Prefs, String>(name: "draft", keys: ["draft"]) {
                        $0.draft
                    }
                    static let setName = StoreSelector<Prefs, (String) -> Void>(name: "setName", keys: []) {
                        $0.setName
                    }
                }

                struct Partial {
                    var name: String? = nil
                    var draft: String? = nil
                    init(name: String? = nil, draft: String? = nil) {
                        self.name = name
                        self.draft = draft
                    }
                    func _apply(to store: Prefs) {
                        if let name {
                            store.name = name
                        }
                        if let draft {
                            store.draft = draft
                        }
                    }
                }

                struct PersistedPartial: Codable {
                    var name: String? = nil
                    init(name: String? = nil) {
                        self.name = name
                    }
                    func _apply(to store: Prefs) {
                        if let name {
                            store.name = name
                        }
                    }
                }
            }

            extension Prefs: SwustandStore {
            }
            """,
            macros: macros
        )
    }
}
