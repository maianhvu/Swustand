import Testing
import Foundation
@testable import Swustand

@Suite struct PersistPartial {
    // AutoStore has no @Transient ⇒ Partial itself is Codable and PersistedPartial aliases it.
    @Test func partialIsCodableWhenNoTransient() throws {
        let p = AutoStore.Partial(value: 5)
        let data = try JSONEncoder().encode(p)
        let back = try JSONDecoder().decode(AutoStore.Partial.self, from: data)
        #expect(back.value == 5)
        let alias: AutoStore.PersistedPartial = p   // typealias PersistedPartial = Partial
        #expect(alias.value == 5)
    }

    // SaveStore has @Transient `scratch` ⇒ Partial mirrors all state; PersistedPartial drops it.
    @Test func persistedPartialExcludesTransientButPartialKeepsIt() throws {
        let full = SaveStore.Partial(theme: "y", size: 1, scratch: 9)
        #expect(full.scratch == 9)

        let pp = SaveStore.PersistedPartial(theme: "x", size: 3)
        let data = try JSONEncoder().encode(pp)
        let back = try JSONDecoder().decode(SaveStore.PersistedPartial.self, from: data)
        #expect(back.theme == "x")
        #expect(back.size == 3)
        // PersistedPartial encodes only persisted keys.
        let json = String(data: data, encoding: .utf8)!
        #expect(!json.contains("scratch"))
    }
}
