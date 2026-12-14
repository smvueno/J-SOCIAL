import Foundation
import WebKit

/// Supplies WebKit’s WebCrypto wrap key so WebKit never touches the login Keychain.
/// SPI: `WKWebsiteDataStore` `_delegate` + `webCryptoMasterKey:`.
@MainActor
final class WebsiteDataStoreCryptoDelegate: NSObject {
    private let masterKey: Data

    init(masterKey: Data = WebCryptoMasterKeyStore.loadOrCreate()) {
        self.masterKey = masterKey
        super.init()
    }

    @objc func webCryptoMasterKey(_ completionHandler: @escaping (Data?) -> Void) {
        completionHandler(masterKey)
    }
}

extension WKWebsiteDataStore {
    /// Attach crypto delegate via private `_delegate` (weak on WebKit side — retain `delegate`).
    func attachWebCryptoDelegate(_ delegate: WebsiteDataStoreCryptoDelegate) {
        setValue(delegate, forKey: "_delegate")
    }
}
