import AppKit

// Route command words (including typos) before AppKit startup. Finder, Xcode and test-host
// flags fall through to the normal app launch.
let commandLineArguments = Array(CommandLine.arguments.dropFirst())
if SwitchMateCLI.isCLIInvocation(commandLineArguments) {
    SwitchMateCLI.main(commandLineArguments)
}

let appDelegate = AppDelegate()
NSApplication.shared.delegate = appDelegate
_ = NSApplicationMain(CommandLine.argc, CommandLine.unsafeArgv)
