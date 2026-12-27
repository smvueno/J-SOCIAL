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

    private struct InUse: Error {}

    @Test
    func deleteProfileRemovesItsData() async {
        var removed: [UUID] = []
        let store = WebProfileStore(removeData: { removed.append($0) })
        let id = UUID()
        _ = store.dataStore(for: id)

        await store.deleteProfile(id, isStillUsed: { false })

        #expect(removed == [id])
    }

    @Test
    func refusedDeleteIsRetriedWithGrowingDelays() async {
        var attempts = 0
        var waits: [Duration] = []
        let store = WebProfileStore(
            removeData: { _ in
                attempts += 1
                if attempts < 3 { throw InUse() }
            },
            sleep: { waits.append($0) }
        )

        await store.deleteProfile(UUID(), isStillUsed: { false })

        #expect(attempts == 3)
        #expect(waits == [.seconds(1), .seconds(5)])
    }

    @Test
    func deleteGivesUpAfterTheLastRetry() async {
        var attempts = 0
        var waits: [Duration] = []
        let store = WebProfileStore(
            removeData: { _ in
                attempts += 1
                throw InUse()
            },
            sleep: { waits.append($0) }
        )

        await store.deleteProfile(UUID(), isStillUsed: { false })

        #expect(attempts == 4)
        #expect(waits == [.seconds(1), .seconds(5), .seconds(20)])
    }

    @Test
    func profileStillUsedByAnotherAccountIsNeverDeleted() async {
        var removed: [UUID] = []
        let store = WebProfileStore(removeData: { removed.append($0) }, sleep: { _ in })

        await store.deleteProfile(UUID(), isStillUsed: { true })

        #expect(removed.isEmpty)
    }

    @Test
    func retryStopsWhenTheProfileIsUsedAgain() async {
        var attempts = 0
        var used = false
        let store = WebProfileStore(
            removeData: { _ in
                attempts += 1
                used = true
                throw InUse()
            },
            sleep: { _ in }
        )

        await store.deleteProfile(UUID(), isStillUsed: { used })

        #expect(attempts == 1)
    }
}
