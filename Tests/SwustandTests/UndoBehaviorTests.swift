import Testing
import Foundation
@testable import Swustand

@Undoable
@Store(.instantiated)
struct UndoCounter {
    var count: Int = 0
    var label: String = "init"
    func increment() { count += 1 }
    func setLabel(_ value: String) { label = value }
    func bump() {
        count += 1
        label = "bumped"
    }
}

@Undoable(limit: 2)
@Store(.instantiated)
struct LimitedUndoStore {
    var count: Int = 0
    func increment() { count += 1 }
}

@Undoable
@Store(.instantiated)
struct FieldLimitUndoStore {
    var tracked: Int = 0
    @UndoLimit(.never) var excluded: Int = 0
    func bumpTracked() { tracked += 1 }
    func bumpExcluded() { excluded += 1 }
}

@Undoable
@Store(.instantiated)
struct PerFieldCapStore {
    @UndoLimit(1) var count: Int = 0
    func increment() { count += 1 }
}

@Undoable
@Store(.instantiated)
struct UnboundedFieldStore {
    @UndoLimit(.unbounded) var pinned: Int = 0
    @UndoLimit(1) var capped: Int = 0
    func bumpPinned() { pinned += 1 }
    func bumpCapped() { capped += 1 }
}

@Suite struct UndoBehavior {
    @Test func undoRevertsLastCommit() {
        let store = UndoCounter()
        store.increment()
        store.increment()
        #expect(store.count == 2)
        store.undo()
        #expect(store.count == 1)
    }

    @Test func redoReplays() {
        let store = UndoCounter()
        store.increment()
        store.undo()
        #expect(store.count == 0)
        store.redo()
        #expect(store.count == 1)
    }

    @Test func canUndoCanRedoFlags() {
        let store = UndoCounter()
        #expect(!store.canUndo)
        #expect(!store.canRedo)
        store.increment()
        #expect(store.canUndo)
        #expect(!store.canRedo)
        store.undo()
        #expect(!store.canUndo)
        #expect(store.canRedo)
    }

    @Test func clearHistory() {
        let store = UndoCounter()
        store.increment()
        store.clearHistory()
        #expect(!store.canUndo)
        #expect(!store.canRedo)
        store.undo()
        #expect(store.count == 1)
    }

    @Test func commitGroupedMultiFieldAction() {
        let store = UndoCounter()
        store.bump()
        #expect(store.count == 1)
        #expect(store.label == "bumped")
        store.undo()
        #expect(store.count == 0)
        #expect(store.label == "init")
    }

    @Test func newCommitClearsRedo() {
        let store = UndoCounter()
        store.increment()
        store.undo()
        #expect(store.canRedo)
        store.increment()
        #expect(!store.canRedo)
    }

    @Test func noDoubleRecordAfterUndo() {
        let store = UndoCounter()
        store.increment()
        store.undo()
        let pastCount = store._storage.undo.map { box in
            box.canUndo ? 1 : 0
        }
        #expect(pastCount == 0)
        store.increment()
        store.undo()
        #expect(store.count == 0)
    }

    @Test func undoFiresSelectSubscribers() async {
        let store = UndoCounter()
        let fired = UndoFlag()
        let sub = store._storage.subscribe(keys: ["count"]) { fired.set() }
        store.increment()
        await pump()
        fired.reset()
        store.undo()
        await pump()
        #expect(fired.value)
        sub.cancel()
    }

    @Test func storeLevelLimitDropsOldest() {
        let store = LimitedUndoStore()
        store.increment()
        store.increment()
        store.increment()
        #expect(store.count == 3)
        store.undo()
        #expect(store.count == 2)
        store.undo()
        #expect(store.count == 1)
        #expect(!store.canUndo)
    }

    @Test func perFieldLimitNeverExcludesField() {
        let store = FieldLimitUndoStore()
        store.bumpExcluded()
        #expect(!store.canUndo)
        store.bumpTracked()
        #expect(store.canUndo)
        store.undo()
        #expect(store.tracked == 0)
        #expect(store.excluded == 1)
    }

    @Test func perFieldCap() {
        let store = PerFieldCapStore()
        store.increment()
        store.increment()
        store.undo()
        #expect(store.count == 1)
        store.undo()
        #expect(store.count == 1)
    }

    @Test func unboundedFieldRetainsFullHistory() {
        let store = UnboundedFieldStore()
        store.bumpPinned()
        store.bumpPinned()
        store.bumpPinned()
        store.undo()
        store.undo()
        store.undo()
        #expect(store.pinned == 0)
    }

    @Test func cappedFieldTrimsPerFieldHistory() {
        let store = UnboundedFieldStore()
        store.bumpCapped()
        store.bumpCapped()
        store.bumpCapped()
        store.undo()
        #expect(store.capped == 2)
        store.undo()
        #expect(store.capped == 2)
    }

    @Test func concurrentWritesDoNotTearHistory() async {
        let store = UndoCounter()
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<20 {
                group.addTask { store.increment() }
            }
        }
        for _ in 0..<20 {
            guard store.canUndo else { break }
            store.undo()
        }
        #expect(store.count == 0)
    }
}

private func pump() async {
    try? await Task.sleep(nanoseconds: 60_000_000)
}

private final class UndoFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var v = false
    var value: Bool { lock.withLock { v } }
    func set() { lock.withLock { v = true } }
    func reset() { lock.withLock { v = false } }
}
