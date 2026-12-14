import Foundation
import Testing
@testable import JSocial

@Suite("WebCryptoMasterKeyStore")
struct WebCryptoMasterKeyStoreTests {
    @Test func normalizeAcceptsRaw16Bytes() {
        let raw = Data((0..<16).map(UInt8.init))
        #expect(WebCryptoMasterKeyStore.normalizeMasterKey(raw) == raw)
    }

    @Test func normalizeAcceptsBase64Of16Bytes() {
        let raw = Data((0..<16).map(UInt8.init))
        let b64 = Data(raw.base64EncodedString().utf8)
        #expect(WebCryptoMasterKeyStore.normalizeMasterKey(b64) == raw)
    }

    @Test func normalizeRejectsWrongSize() {
        #expect(WebCryptoMasterKeyStore.normalizeMasterKey(Data([1, 2, 3])) == nil)
    }
}
