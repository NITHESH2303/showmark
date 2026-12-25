/// The product's own name, in one place. This app is a fork of Freefall
/// (MIT, see LICENSE); its look and name are its own.
public enum Brand {
    /// A working name. Change it here, and every screen follows.
    public static let name = "Project Sky"
    /// What macOS calls the app in System Settings: the app file's own name.
    /// It changes together with the file and bundle id, because that makes
    /// macOS ask for every permission again.
    public static let systemName = "Freefall"
    /// The built-in updater reads Freefall's releases, so it would replace
    /// this app with Freefall. Off until this app has releases of its own.
    public static let hasOwnUpdates = false
}
