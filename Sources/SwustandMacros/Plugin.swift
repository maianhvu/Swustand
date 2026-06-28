import SwiftCompilerPlugin
import SwiftSyntaxMacros

@main
struct SwustandPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        StoreMacro.self,
        StateMacro.self,
        ActionMacro.self,
        TransientMacro.self,
        PersistMacro.self,
        UndoableMacro.self,
        UndoLimitMacro.self,
        LogMacro.self,
    ]
}
