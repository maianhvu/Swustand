#if canImport(SwiftData)
import Testing
import Foundation
import SwiftData
@testable import Swustand

// A @Persist store backed by SwiftData (in-memory for the test).
let sdPersister = try! SwiftDataPersister(inMemory: true)

@Persist(key: "sd", using: sdPersister, skipHydration: true)
@Store(.instantiated)
struct SDStore: Codable {
    var label: String = "none"
    var count: Int = 0
    func set(_ l: String, _ c: Int) { label = l; count = c }
}

@Suite struct SwiftDataPersistence {
    @Test func persisterRoundTrips() async throws {
        let p = try SwiftDataPersister(inMemory: true)
        await p.save(Data([9, 9]), forKey: "k")
        #expect(await p.load(forKey: "k") == Data([9, 9]))
        await p.remove(forKey: "k")
        #expect(await p.load(forKey: "k") == nil)
    }

    @Test func storeSavesAndRestoresViaSwiftData() async {
        let s = SDStore()
        s.set("hello", 42)
        // wait for the async save to land
        for _ in 0..<400 {
            if await sdPersister.load(forKey: "sd") != nil { break }
            try? await Task.sleep(for: .milliseconds(5))
        }
        let restored = SDStore()
        await restored.restore()
        #expect(restored.label == "hello")
        #expect(restored.count == 42)
    }
}
#endif
