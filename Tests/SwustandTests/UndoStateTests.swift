import Testing
@testable import Swustand

#if canImport(SwiftUI)
import SwiftUI
#endif

@Undoable
@Store(.instantiated)
struct UndoStateStore {
    var count: Int = 0
    func increment() { count += 1 }
}

@Suite struct UndoStateTests {
    @Test func reflectsCanUndoCanRedo() {
        let store = UndoStateStore()
        #expect(store.canUndo == false)
        #expect(store.canRedo == false)
        store.increment()
        #expect(store.canUndo == true)
        #expect(store.canRedo == false)
        store.undo()
        #expect(store.canUndo == false)
        #expect(store.canRedo == true)
    }

    #if canImport(SwiftUI)
    @Test func observerUpdatesAfterUndoRedo() async {
        let store = UndoStateStore()
        let observer = UndoStateObserver()
        observer.bind(to: store._storage) {
            let box = store._storage.undo
            return SwustandUndoState(canUndo: box?.canUndo ?? false, canRedo: box?.canRedo ?? false)
        }
        let counter = Counter2()
        let token = observer.objectWillChange.sink { _ in counter.bump() }
        store.increment()
        await pump()
        let afterIncrement = counter.value
        store.undo()
        await pump()
        #expect(counter.value > afterIncrement)
        _ = token
    }
    #endif
}

private func pump() async {
    try? await Task.sleep(nanoseconds: 60_000_000)
}
