import XCTest
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import SwustandMacros

private let macros: [String: Macro.Type] = [
    "_SwustandAction": ActionMacro.self,
]

final class ActionMacroTests: XCTestCase {
    func testVoidActionBodyIsWrappedInTransaction() {
        assertMacroExpansion(
            """
            @_SwustandAction
            func increment() {
                count += 1
            }
            """,
            expandedSource: """
            func increment() {
                _storage.transaction {
                    count += 1
                }
            }
            """,
            macros: macros
        )
    }

    func testActionWithArgumentAndMultipleStatements() {
        assertMacroExpansion(
            """
            @_SwustandAction
            func bump(_ n: Int) {
                count += n
                label = "bumped"
            }
            """,
            expandedSource: """
            func bump(_ n: Int) {
                _storage.transaction {
                    count += n
                    label = "bumped"
                }
            }
            """,
            macros: macros
        )
    }

    func testPartialReturningActionAppliesAndReturns() {
        assertMacroExpansion(
            """
            @_SwustandAction
            func times2() -> Partial {
                Partial(count: count * 2)
            }
            """,
            expandedSource: """
            func times2() -> Partial {
                _storage.transaction {
                    let _swustandPartial: Partial = {
                        Partial(count: count * 2)
                    }()
                    _swustandPartial._apply(to: self)
                    return _swustandPartial
                }
            }
            """,
            macros: macros
        )
    }
}
