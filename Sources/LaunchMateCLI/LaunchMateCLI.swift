import Darwin
import Foundation
import LaunchMateCore

@main
struct LaunchMateCLI {
    static func main() {
        let result = LaunchMateApplication.run(
            arguments: Array(CommandLine.arguments.dropFirst()),
            homeDirectory: FileManager.default.homeDirectoryForCurrentUser,
            runLaunchctl: runLaunchctl
        )

        if !result.standardOutput.isEmpty {
            FileHandle.standardOutput.write(Data(result.standardOutput.utf8))
        }
        if !result.standardError.isEmpty {
            FileHandle.standardError.write(Data(result.standardError.utf8))
        }
        exit(result.exitCode)
    }

    private static func runLaunchctl(arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus
        } catch {
            return 127
        }
    }
}
