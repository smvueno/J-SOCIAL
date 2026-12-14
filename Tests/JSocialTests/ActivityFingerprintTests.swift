import Testing
@testable import JSocial

@Suite("ActivityFingerprint")
struct ActivityFingerprintTests {
    private let salt = "salt-1"

    private func fingerprint(_ key: String) -> ActivityFingerprint {
        ActivityFingerprint(activityKey: key, salt: salt)
    }

    @Test
    func storedFormRoundTrips() throws {
        let fp = fingerprint("tid1\tAda=Hello there\nBob=Yo\nCara")
        #expect(fp.lineCount == 3)
        let stored = fp.stored
        #expect(stored.hasPrefix("fp1\n"))
        #expect(!stored.contains("Ada"))
        #expect(!stored.contains("Hello"))
        #expect(try #require(ActivityFingerprint(stored: stored)) == fp)
    }

    @Test
    func emptyFingerprintStoresAsHeaderOnly() throws {
        #expect(ActivityFingerprint.empty.stored == "fp1")
        #expect(try #require(ActivityFingerprint(stored: "fp1")) == .empty)
        #expect(fingerprint("").stored == "fp1")
    }

    @Test
    func legacyReadableTextIsNotAFingerprint() {
        #expect(ActivityFingerprint(stored: "Ada=Hi") == nil)
        #expect(ActivityFingerprint(stored: "tid1\tAda=Hi\nBob=Yo") == nil)
        #expect(ActivityFingerprint(stored: "") == nil)
    }

    @Test
    func linesWithoutIdentityAreSkipped() {
        #expect(fingerprint("=orphan preview\nAda=Hi").lineCount == 1)
    }

    @Test
    func knowsSameLine() {
        let fp = fingerprint("Ada=Hello")
        #expect(fp.knows("Ada=Hello", salt: salt))
    }

    @Test
    func knowsSameIdWithChangedPreview() {
        let fp = fingerprint("tid1\tAda=Hello")
        #expect(fp.knows("tid1\tAda=Something else entirely", salt: salt))
    }

    @Test
    func differentSaltKnowsNothing() {
        let fp = fingerprint("Ada=Hello")
        #expect(!fp.knows("Ada=Hello", salt: "other"))
    }

    @Test
    func knowsWhenOldPreviewWasEmpty() {
        let fp = fingerprint("Ada")
        #expect(fp.knows("Ada=Now there is text", salt: salt))
    }

    @Test
    func knowsShorterPreviewFromKnownChat() {
        let fp = fingerprint("Ada=Hello there friend")
        #expect(fp.knows("Ada=Hello", salt: salt))
        #expect(fp.knows("Ada=Different", salt: salt))
    }

    @Test
    func knowsPreviewThatOnlyExtendsTheOldOne() {
        let fp = fingerprint("Ada=Hello")
        #expect(fp.knows("Ada=Hello — and more", salt: salt))
        #expect(fp.knows("Ada=Hello   \n", salt: salt))
    }

    @Test
    func doesNotKnowLongerDifferentPreview() {
        let fp = fingerprint("Ada=Hello")
        #expect(!fp.knows("Ada=Goodbye for now", salt: salt))
    }

    @Test
    func doesNotKnowUnknownIdentity() {
        let fp = fingerprint("Ada=Hello")
        #expect(!fp.knows("Bob=Hello", salt: salt))
        #expect(!fp.knows("=Hello", salt: salt))
    }

    @Test
    func idLineDoesNotCoverSameSenderWithoutIdAndDifferentPreview() {
        let fp = fingerprint("tid1\tAda=Hello")
        #expect(!fp.knows("Ada=Goodbye for now", salt: salt))
    }

    @Test
    func mergingKeepsSelfOnConflictAndOrdersSelfFirst() throws {
        let a = fingerprint("Ada=Hello\nBob=Yo")
        let b = fingerprint("Cara=Hi\nAda=Different longer preview")
        let merged = a.merging(b)
        #expect(merged.lineCount == 3)
        #expect(!merged.knows("Ada=Goodbye for now", salt: salt))
        #expect(merged.knows("Cara=Hi", salt: salt))
        let lines = merged.stored.split(separator: "\n")
        #expect(Array(lines.prefix(3)) == Array(a.stored.split(separator: "\n").prefix(3)))
        #expect(a.merging(.empty) == a)
        #expect(ActivityFingerprint.empty.merging(a) == a)
    }
}
