import XCTest
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import SwustandMacros

// Only @Persist is expanded here; @Store stays as a plain attribute so each diagnostic is
// isolated to @Persist's own validation.
private let macros: [String: Macro.Type] = ["Persist": PersistMacro.self]

final class PersistDiagnosticsTests: XCTestCase {
    func testRequiresStore() {
        assertMacroExpansion(
            """
            @Persist
            struct S: Codable {
                var x: Int = 0
            }
            """,
            expandedSource: """
            struct S: Codable {
                var x: Int = 0
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@Persist requires @Store on the same type; add @Store", line: 1, column: 1)
            ],
            macros: macros
        )
    }

    func testRequiresCodable() {
        assertMacroExpansion(
            """
            @Persist
            @Store
            struct S {
                var x: Int = 0
            }
            """,
            expandedSource: """
            @Store
            struct S {
                var x: Int = 0
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@Persist requires the store to conform to Codable; add ': Codable'", line: 1, column: 1)
            ],
            macros: macros
        )
    }

    func testRejectsUserInit() {
        assertMacroExpansion(
            """
            @Persist
            @Store
            struct S: Codable {
                var x: Int = 0
                init() {}
            }
            """,
            expandedSource: """
            @Store
            struct S: Codable {
                var x: Int = 0
                init() {}
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@Persist relies on the generated initializer; remove this custom init()", line: 5, column: 5)
            ],
            macros: macros
        )
    }
}
