import XCTest
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import SwustandMacros

private let macros: [String: Macro.Type] = ["Transient": TransientMacro.self]

final class TransientMacroTests: XCTestCase {
    /// `@Transient` is a pure marker — it emits no peers and leaves the property untouched.
    /// `@Store`/`@Persist` read its presence off the attribute list.
    func testTransientIsANoOpMarker() {
        assertMacroExpansion(
            """
            struct S {
                @Transient var x: Int = 0
            }
            """,
            expandedSource: """
            struct S {
                var x: Int = 0
            }
            """,
            macros: macros
        )
    }
}
