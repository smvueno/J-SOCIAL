import Testing
@testable import JSocial

@Suite("RecentActivityMemory")
struct RecentActivityMemoryTests {
    private let salt = "salt-1"

    @Test
    func remembersSenderAndPreviewTogether() {
        let memory = RecentActivityMemory.empty.remembering("Ada=Hi\ntid1\tBob=Subject — body", salt: salt)
        #expect(memory.knows("Ada=Hi", salt: salt))
        #expect(memory.knows("tid1\tBob=Subject — body", salt: salt))
        #expect(!memory.knows("Ada=Something new", salt: salt))
        #expect(!memory.knows("tid1\tBob=Re: a new reply", salt: salt))
        #expect(!memory.knows("Cara=Hi", salt: salt))
        #expect(!memory.knows("Ada=Hi", salt: "other-salt"))
    }

    @Test
    func lineWithoutPreviewIsNeverRemembered() {
        let memory = RecentActivityMemory.empty.remembering("Ada=\nBob", salt: salt)
        #expect(memory.isEmpty)
        #expect(!memory.knows("Ada=", salt: salt))
    }

    @Test
    func whitespaceAndLongPreviewTailDoNotMatter() {
        let long = String(repeating: "x", count: 64)
        let memory = RecentActivityMemory.empty.remembering("Ada=Hi  there\nBob=\(long)", salt: salt)
        #expect(memory.knows("Ada=Hi there", salt: salt))
        #expect(memory.knows("Bob=\(long) and a longer tail", salt: salt))
    }

    @Test
    func keepsOnlyTheNewestLines() {
        var memory = RecentActivityMemory.empty
        for n in 1...(RecentActivityMemory.capacity + 5) {
            memory = memory.remembering("s\(n)=p\(n)", salt: salt)
        }
        #expect(!memory.knows("s1=p1", salt: salt))
        #expect(!memory.knows("s5=p5", salt: salt))
        #expect(memory.knows("s6=p6", salt: salt))
        #expect(memory.knows("s\(RecentActivityMemory.capacity + 5)=p\(RecentActivityMemory.capacity + 5)", salt: salt))
    }

    @Test
    func seeingALineAgainKeepsItLonger() {
        var memory = RecentActivityMemory.empty.remembering("Ada=Hi", salt: salt)
        for n in 1..<RecentActivityMemory.capacity {
            memory = memory.remembering("s\(n)=p\(n)\nAda=Hi", salt: salt)
        }
        memory = memory.remembering("late=one", salt: salt)
        #expect(memory.knows("Ada=Hi", salt: salt))
        #expect(!memory.knows("s1=p1", salt: salt))
    }

    @Test
    func storedFormRoundTripsWithoutText() throws {
        let memory = RecentActivityMemory.empty.remembering("Zorblax=Quuxwhistle\ntid9\tPlimth=Frob", salt: salt)
        let stored = memory.stored
        #expect(stored.hasPrefix("ra1\n"))
        for needle in ["Zorblax", "Quuxwhistle", "Plimth", "Frob", "tid9"] {
            #expect(!stored.contains(needle))
        }
        #expect(try #require(RecentActivityMemory(stored: stored)) == memory)
        #expect(RecentActivityMemory(stored: "fp1\nabc:0:1:def") == nil)
        #expect(RecentActivityMemory(stored: "Ada=Hi") == nil)
    }
}
