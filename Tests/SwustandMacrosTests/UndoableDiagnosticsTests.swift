import XCTest
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import SwustandMacros

private let undoableMacros: [String: Macro.Type] = ["Undoable": UndoableMacro.self]
private let logMacros: [String: Macro.Type] = ["Log": LogMacro.self]

final class UndoableDiagnosticsTests: XCTestCase {
    func testRequiresStore() {
        assertMacroExpansion(
            """
            @Undoable
            struct S {
                var x: Int = 0
            }
            """,
            expandedSource: """
            struct S {
                var x: Int = 0
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@Undoable requires @Store on the same type; add @Store", line: 1, column: 1)
            ],
            macros: undoableMacros
        )
    }

    func testRejectsUserInit() {
        assertMacroExpansion(
            """
            @Undoable
            @Store
            struct S {
                var x: Int = 0
                init() {}
            }
            """,
            expandedSource: """
            @Store
            struct S {
                var x: Int = 0
                init() {}
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@Undoable relies on the generated initializer; remove this custom init()", line: 5, column: 5)
            ],
            macros: undoableMacros
        )
    }

}

final class LogDiagnosticsTests: XCTestCase {
    func testRequiresStore() {
        assertMacroExpansion(
            """
            @Log
            struct S {
                var x: Int = 0
            }
            """,
            expandedSource: """
            struct S {
                var x: Int = 0
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@Log requires @Store on the same type; add @Store", line: 1, column: 1)
            ],
            macros: logMacros
        )
    }

    func testRejectsUserInit() {
        assertMacroExpansion(
            """
            @Log
            @Store
            struct S {
                var x: Int = 0
                init() {}
            }
            """,
            expandedSource: """
            @Store
            struct S {
                var x: Int = 0
                init() {}
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@Log relies on the generated initializer; remove this custom init()", line: 5, column: 5)
            ],
            macros: logMacros
        )
    }
}
