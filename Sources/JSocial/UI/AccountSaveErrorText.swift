import Foundation

/// The reason shown when adding, editing or removing an account fails.
enum AccountSaveErrorText {
    static func message(for error: Error) -> String {
        switch error as? AccountStoreError {
        case .invalidDraft:
            "Some details are missing or not valid. Check the notes under the fields."
        case .invalidIcon:
            "The chosen image could not be used. Pick a PNG, JPEG, GIF or WebP image."
        case .accountNotFound:
            "This account no longer exists. It may have been removed already."
        case nil:
            "J-SOCIAL could not save the change to disk. \(error.localizedDescription)"
        }
    }
}
