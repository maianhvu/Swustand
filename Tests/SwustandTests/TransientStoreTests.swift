import Testing
@testable import Swustand

// A @Transient property must still behave as ordinary state under @Store — the marker only
// affects persistence (Stage 3). Verifies the peer macro coexists with the injected accessor.
@Store(.instantiated)
struct TransientCounter {
    var count: Int = 0
    @Transient var ephemeral: Int = 5

    func bump() {
        count += 1
        ephemeral += 1
    }
}

@Suite struct TransientUnderStore {
    @Test func transientPropIsStillUsableState() {
        let s = TransientCounter()
        #expect(s.count == 0)
        #expect(s.ephemeral == 5)
        s.bump()
        #expect(s.count == 1)
        #expect(s.ephemeral == 6)
    }

    @Test func transientStillGetsASelector() {
        let s = TransientCounter()
        s.bump()
        #expect(TransientCounter.Selectors.ephemeral.get(s) == 6)
    }
}
