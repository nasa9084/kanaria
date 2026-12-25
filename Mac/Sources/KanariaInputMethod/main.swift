import Carbon
import Cocoa
import InputMethodKit

// The installer runs this once, as the user, so that the input method shows up without logging out
if CommandLine.arguments.contains("--register") {
    let status = TISRegisterInputSource(Bundle.main.bundleURL as CFURL)
    guard status == noErr else {
        FileHandle.standardError.write(Data("cannot register \(Bundle.main.bundlePath): \(status)\n".utf8))
        exit(1)
    }
    exit(0)
}

guard let connectionName = Bundle.main.object(forInfoDictionaryKey: "InputMethodConnectionName") as? String,
    let server = IMKServer(name: connectionName, bundleIdentifier: Bundle.main.bundleIdentifier)
else { fatalError("cannot start the input method server") }

let application = NSApplication.shared
let applicationDelegate = ApplicationDelegate()
application.delegate = applicationDelegate
// The converter takes a moment to read what was learned. Not at the first key
_ = InputServices.shared
withExtendedLifetime(server) { application.run() }

final class ApplicationDelegate: NSObject, NSApplicationDelegate {
    func applicationWillTerminate(_ notification: Notification) {
        InputServices.shared.converter.finishSaving()
    }

    /// Opening the application in Finder while it runs, for those who look for the settings there
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        SettingsWindow.shared.show(.typing)
        return false
    }

    /// Closing the settings must not end the input method
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
