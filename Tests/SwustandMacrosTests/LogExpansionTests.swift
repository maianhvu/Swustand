import XCTest
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import SwustandMacros

private let macros: [String: Macro.Type] = [
    "Store": StoreMacro.self,
    "_SwustandState": StateMacro.self,
    "_SwustandAction": ActionMacro.self,
    "Log": LogMacro.self,
]

final class LogExpansionTests: XCTestCase {
    func testLogExpansion() {
        assertMacroExpansion(
            """
            @Log
            @Store(.instantiated)
            struct Editor {
                var count: Int = 0
                func increment() { count += 1 }
            }
            """,
            expandedSource: """
            struct Editor {
                var count: Int {
                    @storageRestrictions(accesses: _storage)
                    init(initialValue) {
                        _storage.initialize("count", initialValue)
                    }
                    get {
                        _storage.read("count")
                    }
                    nonmutating set {
                        _storage.write("count", newValue)
                    }
                }
                func increment() {
                    _storage.transaction(action: "increment", file: #fileID, function: #function, line: #line) {
                        count += 1
                    }
                }

                func _swustandStartLog() {
                    _storage.logger = LogBox(label: "Editor", logger: ConsoleLogger())
                }

                let _storage = StoreStorage()

                init() {
                    _swustandStartLog()
                }

                enum Selectors {
                    static let count = StoreSelector<Editor, Int>(name: "count", keys: ["count"]) {
                        $0.count
                    }
                    static let increment = StoreSelector<Editor, () -> Void>(name: "increment", keys: []) {
                        $0.increment
                    }
                }

                struct Partial {
                    var count: Int? = nil
                    init(count: Int? = nil) {
                        self.count = count
                    }
                    func _apply(to store: Editor) {
                        if let count {
                            store.count = count
                        }
                    }
                }
            }

            extension Editor: SwustandStore {
            }
            """,
            macros: macros
        )
    }
}
