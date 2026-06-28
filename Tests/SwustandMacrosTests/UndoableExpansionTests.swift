import XCTest
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import SwustandMacros

private let macros: [String: Macro.Type] = [
    "Store": StoreMacro.self,
    "_SwustandState": StateMacro.self,
    "_SwustandAction": ActionMacro.self,
    "Undoable": UndoableMacro.self,
]

final class UndoableExpansionTests: XCTestCase {
    func testMinimalUndoableExpansion() {
        assertMacroExpansion(
            """
            @Undoable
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
                    _storage.transaction {
                        count += 1
                    }
                }

                func undo() {
                    _storage.undo?.undo(_storage)
                }

                func redo() {
                    _storage.undo?.redo(_storage)
                }

                func clearHistory() {
                    _storage.undo?.clear()
                }

                var canUndo: Bool {
                    _storage.undo?.canUndo ?? false
                }

                var canRedo: Bool {
                    _storage.undo?.canRedo ?? false
                }

                func _swustandStartUndo() {
                    let box = UndoBox(
                        limits: [:],
                        storeLimit: nil,
                        trackedKeys: ["count"]
                    )
                    _storage.undo = box
                }

                let _storage = StoreStorage()

                init() {
                    _swustandStartUndo()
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
