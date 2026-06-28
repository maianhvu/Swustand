import XCTest
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import SwustandMacros

private let macros: [String: Macro.Type] = [
    "Store": StoreMacro.self,
    "_SwustandState": StateMacro.self,
    "_SwustandAction": ActionMacro.self,
]

final class StoreDiagnosticsTests: XCTestCase {
    func testParameterizedInitIsRejected() {
        assertMacroExpansion(
            """
            @Store
            struct Bad {
                var x: Int = 0
                init(seed: Int) { x = seed }
            }
            """,
            expandedSource: """
            struct Bad {
                var x: Int {
                    @storageRestrictions(accesses: _storage)
                    init(initialValue) {
                        _storage.initialize("x", initialValue)
                    }
                    get {
                        _storage.read("x")
                    }
                    nonmutating set {
                        _storage.write("x", newValue)
                    }
                }
                init(seed: Int) { x = seed }
            }

            extension Bad: SwustandStore {
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "@Store types must be constructible with no arguments; remove the parameters from this initializer",
                    line: 4,
                    column: 5
                )
            ],
            macros: macros
        )
    }

    func testUndefaultedStateWithoutInitIsRejected() {
        assertMacroExpansion(
            """
            @Store
            struct Bad {
                var x: Int
            }
            """,
            expandedSource: """
            struct Bad {
                var x: Int {
                    @storageRestrictions(accesses: _storage)
                    init(initialValue) {
                        _storage.initialize("x", initialValue)
                    }
                    get {
                        _storage.read("x")
                    }
                    nonmutating set {
                        _storage.write("x", newValue)
                    }
                }
            }

            extension Bad: SwustandStore {
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "state property 'x' needs a default value, or add a parameterless init()",
                    line: 3,
                    column: 5
                )
            ],
            macros: macros
        )
    }
}
