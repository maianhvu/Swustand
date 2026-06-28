import Testing
import Foundation
@testable import Swustand

private final class CounterLog: StoreLogger, @unchecked Sendable {
    let lock = NSLock()
    var entries: [LogEntry] = []

    func log(_ entry: LogEntry) {
        lock.withLock { entries.append(entry) }
    }

    var last: LogEntry? { lock.withLock { entries.last } }
    var count: Int { lock.withLock { entries.count } }
}

private let counterLogger = CounterLog()
private let customLogger = CounterLog()

@Log(using: counterLogger)
@Store(.instantiated)
struct LoggedCounter {
    var count: Int = 0
    func increment() { count += 1 }
    func bump() {
        count += 1
        count += 1
    }
}

@Log(label: "Custom", using: customLogger)
@Store(.instantiated)
struct CustomLoggedStore {
    var value: Int = 0
    func set(_ n: Int) { value = n }
}

@Suite struct LogBehavior {
    @Test func logsChangedKeysAndValues() {
        counterLogger.lock.withLock { counterLogger.entries.removeAll() }
        let store = LoggedCounter()
        store.increment()
        let entry = counterLogger.last
        #expect(entry?.changedKeys == ["count"])
        #expect(entry?.values["count"] == "1")
    }

    @Test func actionNameAndCallSitePopulated() {
        counterLogger.lock.withLock { counterLogger.entries.removeAll() }
        let store = LoggedCounter()
        store.increment()
        let entry = counterLogger.last
        #expect(entry?.action == "increment")
        #expect(entry?.file != nil)
        #expect(entry?.function != nil)
        #expect(entry?.line != nil)
    }

    @Test func multiWriteActionCoalescesIntoOneEntry() {
        counterLogger.lock.withLock { counterLogger.entries.removeAll() }
        let store = LoggedCounter()
        store.bump()
        #expect(counterLogger.count == 1)
        #expect(counterLogger.last?.changedKeys == ["count"])
    }

    @Test func customLoggerViaUsing() {
        let store = CustomLoggedStore()
        #expect(store._storage.logger?.label == "Custom")
        #expect(store._storage.logger?.logger is CounterLog)
    }
}
