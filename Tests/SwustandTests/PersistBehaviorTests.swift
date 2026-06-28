import Testing
import Foundation
@testable import Swustand

// Distinct persister instances per scenario so keys never collide across tests.
let probeSave = InMemoryPersister()
let probeRoundTrip = InMemoryPersister()
let probeAuto = InMemoryPersister()
let probeDrop = InMemoryPersister()
let probeMigrate = InMemoryPersister()
let probeHook = InMemoryPersister()

func pollUntil(_ cond: @escaping @Sendable () async -> Bool) async {
    for _ in 0..<400 {
        if await cond() { return }
        try? await Task.sleep(for: .milliseconds(5))
    }
}

// MARK: - Stores under test

@Persist(key: "save", using: probeSave, skipHydration: true)
@Store(.instantiated)
struct SaveStore: Codable {
    var theme: String = "light"
    var size: Int = 12
    @Transient var scratch: Int = 7
    func setTheme(_ s: String) { theme = s }
    func setSize(_ n: Int) { size = n }
    func touchScratch() { scratch += 1 }
}

@Persist(key: "rt", using: probeRoundTrip, skipHydration: true)
@Store(.instantiated)
struct RTStore: Codable {
    var theme: String = "light"
    var size: Int = 12
    @Transient var scratch: Int = 7
    func setTheme(_ s: String) { theme = s }
    func setSize(_ n: Int) { size = n }
    func touchScratch() { scratch += 1 }
}

@Persist(key: "auto", using: probeAuto)
@Store(.instantiated)
struct AutoStore: Codable {
    var value: Int = 0
    func set(_ n: Int) { value = n }
}

@Persist(key: "drop", version: 5, using: probeDrop, skipHydration: true)
@Store(.instantiated)
struct DropStore: Codable {
    var value: Int = -1
}

@Persist(key: "mig", version: 2, using: probeMigrate, skipHydration: true)
@Store(.instantiated)
struct MigStore: Codable {
    var theme: String = "default"
    var size: Int = 1

    static func migrate(_ data: Data, from version: Int) -> Data? {
        guard let old = try? JSONDecoder().decode([String: String].self, from: data),
              let t = old["theme"] else { return nil }
        struct New: Codable { var theme: String; var size: Int }
        return try? JSONEncoder().encode(New(theme: t, size: 42))
    }
}

nonisolated(unsafe) var rehydrateHookCount = 0

@Persist(key: "hook", using: probeHook, skipHydration: true)
@Store(.instantiated)
struct HookStore: Codable {
    var value: Int = 0
    func onRehydrate() { rehydrateHookCount += 1 }
}

// MARK: - Tests

@Suite struct PersistBehavior {
    @Test func savesOnChangeExcludingTransient() async {
        let s = SaveStore()
        s.setTheme("dark")
        s.setSize(20)
        s.touchScratch()                       // transient → must not appear in payload
        await pollUntil { await probeSave.raw("save") != nil }
        let env = try! JSONDecoder().decode(_PersistEnvelope.self, from: (await probeSave.raw("save"))!)
        let json = String(data: env.data, encoding: .utf8)!
        #expect(json.contains("dark"))
        #expect(json.contains("20"))
        #expect(!json.contains("scratch"))
    }

    @Test func restoreRoundTripsAndResetsTransient() async {
        let s = RTStore()
        s.setTheme("ocean")
        s.setSize(33)
        await pollUntil { await probeRoundTrip.raw("rt") != nil }

        let restored = RTStore()
        await restored.restore()
        #expect(restored.theme == "ocean")
        #expect(restored.size == 33)
        #expect(restored.scratch == 7)         // transient kept its default
    }

    @Test func autoHydratesOnInit() async {
        // Seed storage as if a previous run saved value=99, then a fresh init must pick it up.
        let payload = #"{"value":99}"#.data(using: .utf8)!
        let env = try! JSONEncoder().encode(_PersistEnvelope(v: 0, data: payload))
        await probeAuto.seed(env, forKey: "auto")

        let s = AutoStore()                    // init kicks off async hydration
        await pollUntil { s.value == 99 }
        #expect(s.value == 99)
    }

    @Test func versionMismatchDropsToDefaults() async {
        // Stored under version 1, store wants version 5, no migrate → discard.
        let payload = #"{"value":12345}"#.data(using: .utf8)!
        let env = try! JSONEncoder().encode(_PersistEnvelope(v: 1, data: payload))
        await probeDrop.seed(env, forKey: "drop")

        let s = DropStore()
        await s.restore()
        #expect(s.value == -1)                 // default, not 12345
    }

    @Test func migrateHookTransformsOldData() async {
        let oldPayload = #"{"theme":"legacy"}"#.data(using: .utf8)!
        let env = try! JSONEncoder().encode(_PersistEnvelope(v: 1, data: oldPayload))
        await probeMigrate.seed(env, forKey: "mig")

        let s = MigStore()
        await s.restore()
        #expect(s.theme == "legacy")
        #expect(s.size == 42)                  // filled by migrate
    }

    @Test func onRehydrateHookFires() async {
        let payload = #"{"value":5}"#.data(using: .utf8)!
        let env = try! JSONEncoder().encode(_PersistEnvelope(v: 0, data: payload))
        await probeHook.seed(env, forKey: "hook")

        let before = rehydrateHookCount
        let s = HookStore()
        await s.restore()
        #expect(s.value == 5)
        #expect(rehydrateHookCount == before + 1)
    }
}
