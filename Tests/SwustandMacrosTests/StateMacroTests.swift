import XCTest
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import SwustandMacros

private let macros: [String: Macro.Type] = [
    "_SwustandState": StateMacro.self,
]

final class StateMacroTests: XCTestCase {
    func testStatePropertyBecomesReferenceBackedComputed() {
        assertMacroExpansion(
            """
            @_SwustandState var count: Int = 0
            """,
            expandedSource: """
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
            """,
            macros: macros
        )
    }

    func testStringStatePropertyUsesItsOwnName() {
        assertMacroExpansion(
            """
            @_SwustandState var name: String = "x"
            """,
            expandedSource: """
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
            """,
            macros: macros
        )
    }
}
