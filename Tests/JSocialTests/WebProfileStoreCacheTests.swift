import Testing
@testable import JSocial
import WebKit

@MainActor
struct WebProfileStoreCacheTests {
    @Test
    func dataStoreReusesSameInstancePerProfile() {
        let store = WebProfileStore()
        let id = UUID()
        let first = store.dataStore(for: id)
        let second = store.dataStore(for: id)
        let other = store.dataStore(for: UUID())
        #expect(first === second)
        #expect(first !== other)
    }
}
