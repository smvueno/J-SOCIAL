import Foundation
import Testing
@testable import JSocial

@Suite("AccountIconBackcompat")
struct AccountIconBackcompatTests {
    @Test
    func migrateMonogramKindToMonogramSource() {
        let src = Account.migrateIconSource(
            stored: nil,
            iconKind: .monogram,
            iconValue: nil
        )
        #expect(src == .monogram)
    }

    @Test
    func migrateSfSymbolToSfSymbolSource() {
        let src = Account.migrateIconSource(
            stored: nil,
            iconKind: .sfSymbol,
            iconValue: "envelope.fill"
        )
        #expect(src == .sfSymbol)
    }

    @Test
    func migrateCustomImageToServiceIcon() {
        let src = Account.migrateIconSource(
            stored: nil,
            iconKind: .customImage,
            iconValue: "service"
        )
        #expect(src == .serviceIcon)
    }

    @Test
    func migrateCustomImageToProfilePicture() {
        let src = Account.migrateIconSource(
            stored: nil,
            iconKind: .customImage,
            iconValue: "profile"
        )
        #expect(src == .profilePicture)
    }

    @Test
    func migrateUnknownCustomImageValueKeepsCustomImage() {
        let src = Account.migrateIconSource(
            stored: nil,
            iconKind: .customImage,
            iconValue: "999"
        )
        #expect(src == .customImage)
    }

    @Test
    func storedValueWins() {
        let src = Account.migrateIconSource(
            stored: .profilePicture,
            iconKind: .monogram,
            iconValue: nil
        )
        #expect(src == .profilePicture)
    }

    @Test
    func decodesLegacyAccountsJSONIntoAccount() throws {
        // Legacy fields only — no `iconSource`, no `iconSlug`.
        let json = """
        {
          "accounts": [
            {
              "id": "00000000-0000-0000-0000-000000000001",
              "recipeID": "instagram",
              "shortLabel": "Legacy",
              "groupID": "instagram",
              "profileID": "00000000-0000-0000-0000-000000000002",
              "defaultURL": "https://www.instagram.com/direct/inbox/",
              "iconKind": "customImage",
              "iconValue": "service",
              "keepAlivePolicy": "smartWarm",
              "checkIntervalSeconds": 300,
              "idleCoolSeconds": 1800,
              "openExternalLinks": true,
              "allowedHostSuffixes": [],
              "createdAt": 0,
              "updatedAt": 0
            }
          ]
        }
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let doc = try decoder.decode(AccountsDocument.self, from: json)
        let account = doc.accounts[0]
        #expect(account.iconSource == .serviceIcon)
        #expect(account.iconSlug == nil)
    }
}
