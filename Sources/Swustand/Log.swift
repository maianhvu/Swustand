import Foundation

public struct LogEntry: Sendable {
    public let store: String
    public let action: String?
    public let file: String?
    public let function: String?
    public let line: Int?
    public let changedKeys: [String]
    public let values: [String: String]

    public init(
        store: String,
        action: String?,
        file: String?,
        function: String?,
        line: Int?,
        changedKeys: [String],
        values: [String: String]
    ) {
        self.store = store
        self.action = action
        self.file = file
        self.function = function
        self.line = line
        self.changedKeys = changedKeys
        self.values = values
    }
}

public protocol StoreLogger: Sendable {
    func log(_ entry: LogEntry)
}

#if canImport(os)
import os

public struct ConsoleLogger: StoreLogger {
    public init() {}

    public func log(_ entry: LogEntry) {
        Logger(subsystem: "Swustand", category: entry.store)
            .debug("\(entry.action ?? "—", privacy: .public) \(entry.changedKeys, privacy: .public) \(entry.values, privacy: .public)")
    }
}
#else
public struct ConsoleLogger: StoreLogger {
    public init() {}

    public func log(_ entry: LogEntry) {
        print("[Swustand:\(entry.store)] \(entry.action ?? "—") \(entry.changedKeys) \(entry.values)")
    }
}
#endif

public final class LogBox: @unchecked Sendable {
    public let label: String
    public let logger: any StoreLogger

    public init(label: String, logger: any StoreLogger) {
        self.label = label
        self.logger = logger
    }

    func log(_ ctx: ActionContext?, _ changed: Set<String>, _ storage: StoreStorage) {
        let vals = storage.rawValues(for: changed).mapValues { String(describing: $0) }
        logger.log(LogEntry(
            store: label,
            action: ctx?.action,
            file: ctx?.file,
            function: ctx?.function,
            line: ctx?.line,
            changedKeys: changed.sorted(),
            values: vals
        ))
    }
}
