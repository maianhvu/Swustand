import XCTest
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import SwustandMacros

private let macros: [String: Macro.Type] = [
    "Store": StoreMacro.self,
    "_SwustandState": StateMacro.self,
    "_SwustandAction": ActionMacro.self,
]

final class StoreExpansionTests: XCTestCase {
    func testInstantiatedStoreFullExpansion() {
        assertMacroExpansion(
            """
            @Store(.instantiated)
            struct Counter {
                var count: Int = 0
                func increment() { count += 1 }
                var doubled: Int { count * 2 }
            }
            """,
            expandedSource: """
            struct Counter {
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
                var doubled: Int { count * 2 }

                let _storage = StoreStorage()

                init() {
                }

                enum Selectors {
                    static let count = StoreSelector<Counter, Int>(name: "count", keys: ["count"]) {
                        $0.count
                    }
                    static let doubled = StoreSelector<Counter, Int>(name: "doubled", keys: nil) {
                        $0.doubled
                    }
                    static let increment = StoreSelector<Counter, () -> Void>(name: "increment", keys: []) {
                        $0.increment
                    }
                }

                struct Partial {
                    var count: Int? = nil
                    init(count: Int? = nil) {
                        self.count = count
                    }
                    func _apply(to store: Counter) {
                        if let count {
                            store.count = count
                        }
                    }
                }
            }

            extension Counter: SwustandStore {
            }
            """,
            macros: macros
        )
    }

    func testSingletonStoreFullExpansion() {
        assertMacroExpansion(
            """
            @Store(.singleton)
            struct Flags {
                var on: Bool = false
                func toggle() { on.toggle() }
            }
            """,
            expandedSource: """
            struct Flags {
                var on: Bool {
                    @storageRestrictions(accesses: _storage)
                    init(initialValue) {
                        _storage.initialize("on", initialValue)
                    }
                    get {
                        _storage.read("on")
                    }
                    nonmutating set {
                        _storage.write("on", newValue)
                    }
                }
                func toggle() {
                    _storage.transaction {
                        on.toggle()
                    }
                }

                let _storage = StoreStorage()

                init() {
                }

                static let shared = Flags()

                enum Selectors {
                    static let on = StoreSelector<Flags, Bool>(name: "on", keys: ["on"]) {
                        $0.on
                    }
                    static let toggle = StoreSelector<Flags, () -> Void>(name: "toggle", keys: []) {
                        $0.toggle
                    }
                }

                struct Partial {
                    var on: Bool? = nil
                    init(on: Bool? = nil) {
                        self.on = on
                    }
                    func _apply(to store: Flags) {
                        if let on {
                            store.on = on
                        }
                    }
                }
            }

            extension Flags: SwustandStore, SingletonStore {
            }
            """,
            macros: macros
        )
    }
}
