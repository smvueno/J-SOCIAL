import Foundation
import Testing
@testable import JSocial

@Suite("UnreadNotifyPolicy")
struct UnreadNotifyPolicyTests {
    @Test
    func firstSeedDoesNotNotify() {
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: nil,
            next: "Ada=hi\nBob=yo"
        )
        #expect(added.isEmpty)
    }

    @Test
    func addedLinesPreserveOrder() {
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: "Ada=hi",
            next: "Ada=hi\nBob=yo\nCara=hey"
        )
        #expect(added == ["Bob=yo", "Cara=hey"])
    }

    @Test
    func changedSubtextCountsAsAdded() {
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: "Ada=hi\nBob=old",
            next: "Ada=hi\nBob=new"
        )
        #expect(added == ["Bob=new"])
    }

    @Test
    func removalsAloneDoNotNotify() {
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: "Ada=hi\nBob=yo",
            next: "Ada=hi"
        )
        #expect(added.isEmpty)
        #expect(
            UnreadNotifyPolicy.shouldNotify(
                isMuted: false,
                unreadCount: 1,
                addedLines: added
            ) == false
        )
    }

    @Test
    func mutedBlocksActivityNotify() {
        #expect(
            UnreadNotifyPolicy.shouldNotify(
                isMuted: true,
                unreadCount: 2,
                addedLines: ["Ada=hi"]
            ) == false
        )
    }

    @Test
    func countIncreaseNotify() {
        #expect(UnreadNotifyPolicy.shouldNotify(previous: 1, next: 3, isMuted: false))
        #expect(!UnreadNotifyPolicy.shouldNotify(previous: 3, next: 3, isMuted: false))
        #expect(!UnreadNotifyPolicy.shouldNotify(previous: 1, next: 3, isMuted: true))
    }

    @Test
    func parseActivityLine() {
        let both = UnreadNotifyPolicy.parseActivityLine("Ada=hello there")
        #expect(both.id == nil)
        #expect(both.sender == "Ada")
        #expect(both.preview == "hello there")
        let senderOnly = UnreadNotifyPolicy.parseActivityLine("Ada")
        #expect(senderOnly.sender == "Ada")
        #expect(senderOnly.preview == nil)
        let withID = UnreadNotifyPolicy.parseActivityLine("tid123\tme=ka — ka")
        #expect(withID.id == "tid123")
        #expect(withID.sender == "me")
        #expect(withID.preview == "ka — ka")
        #expect(withID.identity == "tid123")
    }

    @Test
    func previewEnrichmentSameSenderIsNotAdded() {
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: "me=Testt",
            next: "me=Testt — testt"
        )
        #expect(added.isEmpty)
        #expect(UnreadNotifyPolicy.isPreviewEnrichment(old: "Testt", new: "Testt — testt"))
    }

    @Test
    func emptyPreviewFilledSameSenderIsNotAdded() {
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: "Ada=",
            next: "Ada=hello"
        )
        #expect(added.isEmpty)
        #expect(UnreadNotifyPolicy.isPreviewEnrichment(old: "", new: "hello"))
    }

    @Test
    func unrelatedPreviewChangeSameSenderIsAdded() {
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: "Ada=hi",
            next: "Ada=bye"
        )
        #expect(added == ["Ada=bye"])
        #expect(!UnreadNotifyPolicy.isPreviewEnrichment(old: "hi", new: "bye"))
    }

    @Test
    func newSenderStillAddedAlongsideEnrichment() {
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: "me=Testt",
            next: "me=Testt — testt\nBob=yo"
        )
        #expect(added == ["Bob=yo"])
    }

    @Test
    func threadIdAllowsTwoMailsFromSameSender() {
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: "tid1\tme=first — a",
            next: "tid1\tme=first — a\ntid2\tme=second — b"
        )
        #expect(added == ["tid2\tme=second — b"])
    }

    @Test
    func stableIdPreviewFlickerIsNotAdded() {
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: "tid1\tme=ka — ka",
            next: "tid1\tme=ka — ka extra"
        )
        #expect(added.isEmpty)
    }

    @Test
    func compactActivityKeyPreservesAllIdentities() {
        let longPreview = String(repeating: "x", count: 200)
        var lines: [String] = []
        for i in 1...20 {
            lines.append("tid\(i)\tsender\(i)=\(longPreview)")
        }
        let raw = lines.joined(separator: "\n")
        // Old 2000-char cut dropped later ids; compact must keep all 20.
        #expect(raw.count > 2000)
        let compact = UnreadNotifyPolicy.compactActivityKey(raw)
        #expect(UnreadNotifyPolicy.activityLineCount(compact) == 20)
        let added = UnreadNotifyPolicy.addedActivityLines(previous: compact, next: compact)
        #expect(added.isEmpty)
    }

    @Test
    func incompleteMapDetectedWhenMappedBelowUnread() {
        let prev = (1...11).map { "tid\($0)\ts\($0)=p" }.joined(separator: "\n")
        let next = (1...3).map { "tid\($0)\ts\($0)=p" }.joined(separator: "\n")
        #expect(
            UnreadNotifyPolicy.isIncompleteActivityMap(
                previous: prev,
                next: next,
                unreadCount: 11
            )
        )
        #expect(
            !UnreadNotifyPolicy.isIncompleteActivityMap(
                previous: prev,
                next: prev,
                unreadCount: 11
            )
        )
    }

    @Test
    func restoredLineCountCountsAsPreviousBaseline() {
        let next = (1...3).map { "tid\($0)\ts\($0)=p" }.joined(separator: "\n")
        #expect(
            !UnreadNotifyPolicy.isIncompleteActivityMap(
                previous: "",
                next: next,
                unreadCount: 11
            )
        )
        #expect(
            UnreadNotifyPolicy.isIncompleteActivityMap(
                previous: "",
                next: next,
                unreadCount: 11,
                restoredLineCount: 11
            )
        )
        #expect(
            !UnreadNotifyPolicy.isIncompleteActivityMap(
                previous: "",
                next: next,
                unreadCount: 3,
                restoredLineCount: 11
            )
        )
    }

    @Test
    func mergeKeepsMissingIdentitiesFromPrevious() {
        let prev = "tid1\ta=1\ntid2\tb=2\ntid3\tc=3"
        let next = "tid1\ta=1\ntid9\tz=new"
        let merged = UnreadNotifyPolicy.mergeActivityKeys(previous: prev, next: next)
        let ids = Set(
            merged.split(separator: "\n").compactMap {
                UnreadNotifyPolicy.parseActivityLine(String($0)).identity
            }
        )
        #expect(ids == Set(["tid1", "tid2", "tid3", "tid9"]))
    }

    @Test
    func activityDecisionFirstSeedIsSilent() {
        let added = UnreadNotifyPolicy.addedActivityLines(
            previous: nil,
            next: "Ada=hi"
        )
        #expect(added.isEmpty)
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: false,
                previousActivity: nil,
                addedLines: added,
                unreadCount: 1,
                priorNotified: 0,
                previousBadgeCount: 0,
                hasPendingWeak: false
            ) == .silent
        )
    }

    @Test
    func activityDecisionFocusOnAddedLines() {
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: false,
                previousActivity: "Ada=hi",
                addedLines: ["Bob=yo"],
                unreadCount: 2,
                priorNotified: 1,
                previousBadgeCount: 1,
                hasPendingWeak: false
            ) == .focus
        )
    }

    @Test
    func activityDecisionScheduleWeakOnCountUpNoLines() {
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: false,
                previousActivity: "Ada=hi",
                addedLines: [],
                unreadCount: 2,
                priorNotified: 1,
                previousBadgeCount: 1,
                hasPendingWeak: false
            ) == .scheduleWeak
        )
    }

    @Test
    func activityDecisionKeepPendingWhenCountUpAlreadyDeferred() {
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: false,
                previousActivity: "Ada=hi",
                addedLines: [],
                unreadCount: 2,
                priorNotified: 1,
                previousBadgeCount: 1,
                hasPendingWeak: true
            ) == .keepPendingWeak
        )
    }

    @Test
    func activityDecisionKeepPendingWhenIncompleteBaselineCaughtUp() {
        // Title path already advanced priorNotified to match unread; incomplete remount
        // has no added lines and shouldNotify(count) is false — keep pending weak.
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: false,
                previousActivity: "tid1\ts1=p1\ntid2\ts2=p2",
                addedLines: [],
                unreadCount: 6,
                priorNotified: 6,
                previousBadgeCount: 5,
                hasPendingWeak: true
            ) == .keepPendingWeak
        )
    }

    @Test
    func activityDecisionSilentWhenMuted() {
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: true,
                previousActivity: "Ada=hi",
                addedLines: ["Bob=yo"],
                unreadCount: 2,
                priorNotified: 1,
                previousBadgeCount: 1,
                hasPendingWeak: false
            ) == .silent
        )
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: true,
                previousActivity: "Ada=hi",
                addedLines: [],
                unreadCount: 2,
                priorNotified: 1,
                previousBadgeCount: 1,
                hasPendingWeak: true
            ) == .silent
        )
    }

    @Test
    func activityDecisionLinesAfterCountOnlyBannerAreTheSameNews() {
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: false,
                previousActivity: "",
                addedLines: ["Ada=hi"],
                unreadCount: 1,
                priorNotified: 1,
                previousBadgeCount: 1,
                hasPendingWeak: false,
                countOnlyNotified: 1
            ) == .silent
        )
    }

    @Test
    func activityDecisionCountAboveCountOnlyBannerIsNews() {
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: false,
                previousActivity: "",
                addedLines: ["Bob=yo", "Ada=hi"],
                unreadCount: 2,
                priorNotified: 1,
                previousBadgeCount: 1,
                hasPendingWeak: false,
                countOnlyNotified: 1
            ) == .focus
        )
    }

    @Test
    func activityDecisionKnownLinesComingBackAreSilent() {
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: false,
                previousActivity: "Bob=yo",
                addedLines: [],
                unreadCount: 2,
                priorNotified: 1,
                previousBadgeCount: 1,
                hasPendingWeak: true,
                reappearedLineCount: 1
            ) == .silent
        )
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: false,
                previousActivity: "Bob=yo",
                addedLines: ["Cara=new"],
                unreadCount: 3,
                priorNotified: 1,
                previousBadgeCount: 1,
                hasPendingWeak: false,
                reappearedLineCount: 1
            ) == .focus
        )
    }

    @Test
    func countOnlyNotifiedNeverExceedsUnread() {
        #expect(UnreadNotifyPolicy.countOnlyNotified(nil, afterCount: 3) == nil)
        #expect(UnreadNotifyPolicy.countOnlyNotified(2, afterCount: 3) == 2)
        #expect(UnreadNotifyPolicy.countOnlyNotified(2, afterCount: 1) == 1)
        #expect(UnreadNotifyPolicy.countOnlyNotified(2, afterCount: 0) == nil)
    }

    @Test
    func activityDecisionSilentOnFalseBump() {
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: false,
                previousActivity: "Ada=hi",
                addedLines: [],
                unreadCount: 1,
                priorNotified: 1,
                previousBadgeCount: 1,
                hasPendingWeak: false
            ) == .silent
        )
        // Count dropped with pending → cancel (silent).
        #expect(
            UnreadNotifyPolicy.activityNotifyDecision(
                isMuted: false,
                previousActivity: "Ada=hi",
                addedLines: [],
                unreadCount: 0,
                priorNotified: 2,
                previousBadgeCount: 2,
                hasPendingWeak: true
            ) == .silent
        )
    }
}
