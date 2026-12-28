/// The product's own name, in one place. This app is a fork of Freefall
/// (MIT, see LICENSE); its look and name are its own.
public enum Brand {
    /// Change it here, and every screen follows.
    public static let name = "Showmark"
    /// What macOS calls the app in System Settings: the app file's own name.
    /// It changes together with the file and bundle id, because that makes
    /// macOS ask for every permission again.
    public static let systemName = "Showmark"
    /// The built-in updater reads Freefall's releases, so it would replace
    /// this app with Freefall. Off until this app has releases of its own.
    public static let hasOwnUpdates = false
    /// The brain's fixed messages still carry the name of the project this app
    /// is built on; people see this app's name instead. File paths stay as they are.
    public static func ownWords(_ message: String) -> String {
        message.replacingOccurrences(of: "(?<![/.\\w])Freefall(?![/\\w])", with: name, options: .regularExpression)
    }
}
