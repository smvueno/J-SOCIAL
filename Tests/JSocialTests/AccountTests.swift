import Foundation
import Testing
@testable import JSocial

@Suite("Account")
struct AccountTests {
    @Test
    func encodeDecodeRoundTrip() throws {
        var account = Account(
            recipeID: RecipeID.instagram,
            shortLabel: "Client A",
            defaultURL: URL(string: "https://www.instagram.com/direct/inbox/")!,
            unreadCount: 3,
            sortOrder: 1
        )
        account.countOnlyNotified = 2
        account.recentActivityKey = "ra1\n0123456789abcdef"

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970

        let data = try encoder.encode(account)
        let decoded = try decoder.decode(Account.self, from: data)
        #expect(decoded.id == account.id)
        #expect(decoded.recipeID == account.recipeID)
        #expect(decoded.shortLabel == account.shortLabel)
        #expect(decoded.title() == "Instagram — Client A")
        #expect(decoded.groupID == account.groupID)
        #expect(decoded.profileID == account.profileID)
        #expect(decoded.defaultURL == account.defaultURL)
        #expect(decoded.lastURL == account.lastURL)
        #expect(decoded.unreadCount == account.unreadCount)
        #expect(decoded.notifiedUnreadCount == account.notifiedUnreadCount)
        #expect(decoded.notifiedActivityKey == account.notifiedActivityKey)
        #expect(decoded.countOnlyNotified == account.countOnlyNotified)
        #expect(decoded.recentActivityKey == account.recentActivityKey)
        #expect(decoded.isMuted == account.isMuted)
        #expect(decoded.sortOrder == account.sortOrder)
        #expect(decoded.keepAlivePolicy == .smartWarm)
        #expect(decoded.checkIntervalSeconds == AccountKeepAliveLimits.defaultIntervalSeconds)
        #expect(decoded.idleCoolSeconds == AccountKeepAliveLimits.defaultIdleCoolSeconds)
        #expect(decoded.lastSelectedAt == nil)
        #expect(decoded.openExternalLinks == true)
        #expect(Int(decoded.createdAt.timeIntervalSince1970) == Int(account.createdAt.timeIntervalSince1970))
        #expect(Int(decoded.updatedAt.timeIntervalSince1970) == Int(account.updatedAt.timeIntervalSince1970))
    }

    @Test
    func legacyServiceKindKeyMigratesToRecipeID() throws {
        let json = """
        {
          "id": "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA",
          "serviceKind": "instagram",
          "displayName": "Legacy",
          "shortLabel": "Leg",
          "groupID": "instagram",
          "profileID": "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB",
          "defaultURL": "https://www.instagram.com/",
          "unreadCount": 0,
          "isMuted": false,
          "sortOrder": 0,
          "createdAt": 1700000000,
          "updatedAt": 1700000000
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let decoded = try decoder.decode(Account.self, from: Data(json.utf8))
        #expect(decoded.recipeID == RecipeID.instagram)
        #expect(decoded.shortLabel == "Leg")
        #expect(decoded.title() == "Instagram — Leg")
        #expect(decoded.keepAlivePolicy == .smartWarm)
        #expect(decoded.checkIntervalSeconds == AccountKeepAliveLimits.defaultIntervalSeconds)
        #expect(decoded.idleCoolSeconds == AccountKeepAliveLimits.defaultIdleCoolSeconds)
        #expect(decoded.notifiedUnreadCount == 0)
        #expect(decoded.notifiedActivityKey == nil)
        #expect(decoded.countOnlyNotified == nil)
        #expect(decoded.recentActivityKey == nil)
    }

    @Test
    func checkIntervalIsClamped() {
        let low = Account(
            recipeID: RecipeID.custom,
            shortLabel: "A",
            defaultURL: URL(string: "https://example.com")!,
            checkIntervalSeconds: 5
        )
        let high = Account(
            recipeID: RecipeID.custom,
            shortLabel: "B",
            defaultURL: URL(string: "https://example.com")!,
            checkIntervalSeconds: 99_999
        )
        #expect(low.checkIntervalSeconds == AccountKeepAliveLimits.minIntervalSeconds)
        #expect(high.checkIntervalSeconds == AccountKeepAliveLimits.maxIntervalSeconds)
        #expect(AccountKeepAliveLimits.maxIntervalSeconds == 86_400)
    }

    @Test
    func intervalPresetsMatchLadderThroughOneDay() {
        #expect(AccountKeepAliveLimits.intervalPresetsSeconds == [
            300, 900, 1_800, 3_600, 10_800, 21_600, 43_200, 86_400,
        ])
        #expect(AccountKeepAliveLimits.minIntervalSeconds == 300)
        #expect(AccountKeepAliveLimits.defaultIntervalSeconds == 300)
        #expect(AccountKeepAliveLimits.presetLabel(for: 86_400) == "1 day")
        #expect(AccountKeepAliveLimits.presetLabel(for: 900) == "15 minutes")
    }

    @Test
    func selectablePoliciesAreThreeModesOnly() {
        #expect(AccountKeepAlivePolicy.allCases == [.alwaysWarm, .smartWarm, .scheduledCheck])
    }

    @Test
    func idleCoolPresetsMatchKeepLoadedLadder() {
        #expect(AccountKeepAliveLimits.idleCoolPresetsSeconds == [
            300, 600, 900, 1_800,
        ])
        #expect(AccountKeepAliveLimits.defaultIdleCoolSeconds == 600)
        #expect(AccountKeepAliveLimits.minIdleCoolSeconds == 300)
        #expect(AccountKeepAliveLimits.maxIdleCoolSeconds == 1_800)
        #expect(AccountKeepAliveLimits.idleCoolLabel(for: 300) == "5 minutes")
        #expect(AccountKeepAliveLimits.idleCoolLabel(for: 600) == "10 minutes")
        #expect(AccountKeepAliveLimits.idleCoolLabel(for: 1_800) == "30 minutes")
    }

    @Test
    func idleCoolIsClampedToThirtyMinutesMax() {
        let low = Account(
            recipeID: RecipeID.custom,
            shortLabel: "A",
            defaultURL: URL(string: "https://example.com")!,
            idleCoolSeconds: 5
        )
        let legacyHour = Account(
            recipeID: RecipeID.custom,
            shortLabel: "B",
            defaultURL: URL(string: "https://example.com")!,
            idleCoolSeconds: 3_600
        )
        #expect(low.idleCoolSeconds == AccountKeepAliveLimits.minIdleCoolSeconds)
        #expect(legacyHour.idleCoolSeconds == AccountKeepAliveLimits.maxIdleCoolSeconds)
    }

    @Test
    func missingGroupDatesAndProfileDecodeWithSafeDefaults() throws {
        let json = """
        {
          "id": "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA",
          "recipeID": "whatsApp",
          "shortLabel": "Old",
          "defaultURL": "https://web.whatsapp.com/"
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let before = Date()
        let decoded = try decoder.decode(Account.self, from: Data(json.utf8))
        #expect(decoded.groupID == RecipeCatalog.shared.recipe(id: RecipeID.whatsApp).groupId)
        #expect(decoded.createdAt >= before)
        #expect(decoded.updatedAt >= before)
        #expect(decoded.shortLabel == "Old")
    }

    @Test
    func legacyColdOnLeaveDecodesAsScheduledPreservingInterval() throws {
        let json = """
        {
          "id": "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA",
          "recipeID": "custom",
          "shortLabel": "Leg",
          "groupID": "custom",
          "profileID": "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB",
          "defaultURL": "https://example.com/",
          "unreadCount": 0,
          "isMuted": false,
          "sortOrder": 0,
          "keepAlivePolicy": "coldOnLeave",
          "checkIntervalSeconds": 900,
          "createdAt": 1700000000,
          "updatedAt": 1700000000
        }
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let decoded = try decoder.decode(Account.self, from: Data(json.utf8))
        #expect(decoded.keepAlivePolicy == .scheduledCheck)
        #expect(decoded.checkIntervalSeconds == 900)
    }

    @Test
    func negativeUnreadCountClampedToZero() {
        let account = Account(
            recipeID: RecipeID.gmail,
            shortLabel: "Mail",
            defaultURL: URL(string: "https://mail.google.com/")!,
            unreadCount: -5
        )
        #expect(account.unreadCount == 0)
    }
}
