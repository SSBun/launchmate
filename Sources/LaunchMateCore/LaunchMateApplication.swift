import ArgumentParser
import CryptoKit
import Foundation

private let launchMateVersion = "0.1.0"

/// The observable result of running a LaunchMate command.
public struct LaunchMateResult {
    public let exitCode: Int32
    public let standardOutput: String
    public let standardError: String
}

/// Runs LaunchMate commands against an explicit user home directory.
public enum LaunchMateApplication {
    public static func run(
        arguments: [String],
        homeDirectory: URL,
        runLaunchctl: ([String]) -> Int32
    ) -> LaunchMateResult {
        if arguments == ["--version"] {
            return LaunchMateResult(
                exitCode: 0,
                standardOutput: launchMateVersion + "\n",
                standardError: ""
            )
        }
        if arguments == ["--help"] || arguments == ["-h"] {
            return LaunchMateResult(
                exitCode: 0,
                standardOutput: LaunchMateCommand.helpMessage() + "\n",
                standardError: ""
            )
        }
        if let helpMessage = subcommandHelpMessage(arguments: arguments) {
            return LaunchMateResult(
                exitCode: 0,
                standardOutput: helpMessage + "\n",
                standardError: ""
            )
        }

        let command: any ParsableCommand
        do {
            command = try LaunchMateCommand.parseAsRoot(arguments)
        } catch {
            return LaunchMateResult(
                exitCode: 2,
                standardOutput: "",
                standardError: LaunchMateCommand.fullMessage(for: error, columns: 80) + "\n"
            )
        }

        do {
            var standardOutput = ""
            if let timerAdd = command as? TimerAddCommand {
                let plistURL = try timerAdd.writeLaunchAgent(homeDirectory: homeDirectory)
                let status = runLaunchctl([
                    "bootstrap",
                    "gui/\(getuid())",
                    plistURL.path,
                ])
                guard status == 0 else {
                    do {
                        try rollbackAddedTask(
                            named: timerAdd.name,
                            homeDirectory: homeDirectory
                        )
                    } catch {
                        return LaunchMateResult(
                            exitCode: 5,
                            standardOutput: "",
                            standardError: "Failed to roll back '\(plistURL.path)': \(error.localizedDescription)\n"
                        )
                    }
                    return LaunchMateResult(
                        exitCode: 5,
                        standardOutput: "",
                        standardError: "launchctl bootstrap failed with status \(status)\n"
                    )
                }
            } else if let startupAdd = command as? StartupAddCommand {
                let plistURL = try startupAdd.writeLaunchAgent(homeDirectory: homeDirectory)
                let status = runLaunchctl([
                    "bootstrap",
                    "gui/\(getuid())",
                    plistURL.path,
                ])
                guard status == 0 else {
                    do {
                        try rollbackAddedTask(
                            named: startupAdd.name,
                            homeDirectory: homeDirectory
                        )
                    } catch {
                        return LaunchMateResult(
                            exitCode: 5,
                            standardOutput: "",
                            standardError: "Failed to roll back '\(plistURL.path)': \(error.localizedDescription)\n"
                        )
                    }
                    return LaunchMateResult(
                        exitCode: 5,
                        standardOutput: "",
                        standardError: "launchctl bootstrap failed with status \(status)\n"
                    )
                }
            } else if command is ListCommand {
                standardOutput = try listManagedTasks(homeDirectory: homeDirectory)
            } else if let run = command as? RunCommand {
                let task = try managedTask(named: run.name, homeDirectory: homeDirectory)
                let status = runLaunchctl([
                    "kickstart",
                    "gui/\(getuid())/\(task.label)",
                ])
                guard status == 0 else {
                    return LaunchMateResult(
                        exitCode: 5,
                        standardOutput: "",
                        standardError: "launchctl kickstart failed with status \(status)\n"
                    )
                }
            } else if let disable = command as? DisableCommand {
                let task = try managedTask(named: disable.name, homeDirectory: homeDirectory)
                let status = runLaunchctl([
                    "disable",
                    "gui/\(getuid())/\(task.label)",
                ])
                guard status == 0 else {
                    return LaunchMateResult(
                        exitCode: 5,
                        standardOutput: "",
                        standardError: "launchctl disable failed with status \(status)\n"
                    )
                }
            } else if let enable = command as? EnableCommand {
                let task = try managedTask(named: enable.name, homeDirectory: homeDirectory)
                let status = runLaunchctl([
                    "enable",
                    "gui/\(getuid())/\(task.label)",
                ])
                guard status == 0 else {
                    return LaunchMateResult(
                        exitCode: 5,
                        standardOutput: "",
                        standardError: "launchctl enable failed with status \(status)\n"
                    )
                }
            } else if let remove = command as? RemoveCommand {
                let task = try managedTask(named: remove.name, homeDirectory: homeDirectory)
                let status = runLaunchctl([
                    "bootout",
                    "gui/\(getuid())/\(task.label)",
                ])
                guard status == 0 else {
                    return LaunchMateResult(
                        exitCode: 5,
                        standardOutput: "",
                        standardError: "launchctl bootout failed with status \(status)\n"
                    )
                }
                do {
                    try deleteManagedTask(task, homeDirectory: homeDirectory)
                } catch let error as LaunchMateRemovalError {
                    var message = error.localizedDescription
                    if !error.isCommitted {
                        let recoveryStatus = runLaunchctl([
                            "bootstrap",
                            "gui/\(getuid())",
                            task.plistPath,
                        ])
                        if recoveryStatus != 0 {
                            message += "; launchctl bootstrap recovery failed with status \(recoveryStatus)"
                        }
                    }
                    return LaunchMateResult(
                        exitCode: 5,
                        standardOutput: "",
                        standardError: message + "\n"
                    )
                } catch {
                    return LaunchMateResult(
                        exitCode: 5,
                        standardOutput: "",
                        standardError: "Failed to remove '\(task.plistPath)': \(error.localizedDescription)\n"
                    )
                }
            } else {
                return LaunchMateResult(
                    exitCode: 2,
                    standardOutput: "",
                    standardError: "Unsupported command\n"
                )
            }

            return LaunchMateResult(
                exitCode: 0,
                standardOutput: standardOutput,
                standardError: ""
            )
        } catch let error as ValidationError {
            return LaunchMateResult(
                exitCode: 2,
                standardOutput: "",
                standardError: LaunchMateCommand.fullMessage(for: error, columns: 80) + "\n"
            )
        } catch let error as LaunchMateSecurityError {
            return LaunchMateResult(
                exitCode: 4,
                standardOutput: "",
                standardError: "\(error)\n"
            )
        } catch {
            return LaunchMateResult(
                exitCode: 5,
                standardOutput: "",
                standardError: error.localizedDescription + "\n"
            )
        }
    }
}

private struct LaunchMateCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "launchmate",
        abstract: "Create and manage user launchd timer and login tasks.",
        discussion: """
            LaunchMate manages LaunchAgents for the current user only.
            Use timer commands for fixed-interval jobs and startup commands for login jobs.
            """,
        version: launchMateVersion,
        subcommands: [
            TimerCommand.self,
            StartupCommand.self,
            ListCommand.self,
            RunCommand.self,
            DisableCommand.self,
            EnableCommand.self,
            RemoveCommand.self,
        ]
    )
}

private struct ListCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List LaunchMate-managed tasks and their schedules."
    )
}

private struct RunCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "run",
        abstract: "Start a managed task immediately with launchctl kickstart."
    )

    @Argument(help: "The managed task name.")
    var name: String
}

private struct DisableCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "disable",
        abstract: "Disable a managed task without removing its plist or manifest entry."
    )

    @Argument(help: "The managed task name.")
    var name: String
}

private struct EnableCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "enable",
        abstract: "Re-enable a previously disabled managed task."
    )

    @Argument(help: "The managed task name.")
    var name: String
}

private struct RemoveCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "remove",
        abstract: "Unload and delete a managed task after provenance checks pass."
    )

    @Argument(help: "The managed task name.")
    var name: String
}

private struct StartupCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "startup",
        abstract: "Manage tasks that run when their LaunchAgent loads, including at login.",
        subcommands: [StartupAddCommand.self]
    )
}

private struct StartupAddCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "add",
        abstract: "Create and bootstrap a login task for the current user.",
        discussion: """
            The created LaunchAgent uses RunAtLoad, so the command can run immediately when added and again on future logins.
            """
    )

    @Argument(help: "A unique task name.")
    var name: String

    @Argument(parsing: .remaining, help: "The command and arguments to run.")
    var command: [String]

    func writeLaunchAgent(homeDirectory: URL) throws -> URL {
        try validateTaskName(name)
        let launchAgentsDirectory = homeDirectory
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        try createLaunchAgentsDirectory(at: launchAgentsDirectory, homeDirectory: homeDirectory)

        let label = "dev.launchmate.\(name)"
        let plistURL = launchAgentsDirectory.appendingPathComponent("\(label).plist")
        try rejectSymlinks(
            below: homeDirectory,
            pathComponents: ["Library", "LaunchAgents", "\(label).plist"]
        )
        guard !FileManager.default.fileExists(atPath: plistURL.path) else {
            throw ValidationError("Task '\(name)' already exists.")
        }
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": command,
            "RunAtLoad": true,
        ]
        let data = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try data.write(to: plistURL, options: .atomic)
        try saveManagedTask(
            ManagedTask(
                name: name,
                label: label,
                kind: "startup",
                schedule: "login",
                plistPath: plistURL.path,
                contentSHA256: sha256Hex(data)
            ),
            plistURL: plistURL,
            homeDirectory: homeDirectory
        )
        return plistURL
    }
}

private struct TimerCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "timer",
        abstract: "Manage tasks that run at a fixed interval.",
        subcommands: [TimerAddCommand.self]
    )
}

private struct TimerAddCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "add",
        abstract: "Create and bootstrap a fixed-interval task for the current user.",
        discussion: """
            Intervals use the suffixes s, m, h, and d for seconds, minutes, hours, and days.
            The task is registered as a LaunchAgent and starts on the configured interval after bootstrap.
            """
    )

    @Argument(help: "A unique task name.")
    var name: String

    @Option(help: "The interval between runs.")
    var every: String

    @Argument(parsing: .remaining, help: "The command and arguments to run.")
    var command: [String]

    func writeLaunchAgent(homeDirectory: URL) throws -> URL {
        try validateTaskName(name)
        guard
            let unit = every.last,
            let value = Int(every.dropLast()),
            value > 0
        else {
            throw ValidationError("Interval must be a positive number followed by s, m, h, or d.")
        }
        let multiplier: Int
        switch unit {
        case "s": multiplier = 1
        case "m": multiplier = 60
        case "h": multiplier = 3_600
        case "d": multiplier = 86_400
        default:
            throw ValidationError("Interval must be a positive number followed by s, m, h, or d.")
        }
        let (interval, overflow) = value.multipliedReportingOverflow(by: multiplier)
        guard !overflow else {
            throw ValidationError("Interval is too large.")
        }

        let launchAgentsDirectory = homeDirectory
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        try createLaunchAgentsDirectory(at: launchAgentsDirectory, homeDirectory: homeDirectory)

        let label = "dev.launchmate.\(name)"
        let plistURL = launchAgentsDirectory.appendingPathComponent("\(label).plist")
        try rejectSymlinks(
            below: homeDirectory,
            pathComponents: ["Library", "LaunchAgents", "\(label).plist"]
        )
        guard !FileManager.default.fileExists(atPath: plistURL.path) else {
            throw ValidationError("Task '\(name)' already exists.")
        }
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": command,
            "StartInterval": interval,
        ]
        let data = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try data.write(to: plistURL, options: .atomic)
        try saveManagedTask(
            ManagedTask(
                name: name,
                label: label,
                kind: "timer",
                schedule: every,
                plistPath: plistURL.path,
                contentSHA256: sha256Hex(data)
            ),
            plistURL: plistURL,
            homeDirectory: homeDirectory
        )
        return plistURL
    }
}

private func validateTaskName(_ name: String) throws {
    let allowedCharacters = CharacterSet.alphanumerics
        .union(CharacterSet(charactersIn: "-_"))
    guard
        !name.isEmpty,
        name.unicodeScalars.allSatisfy(allowedCharacters.contains)
    else {
        throw ValidationError("Task name may contain only letters, numbers, hyphens, and underscores.")
    }
}

private struct ManagedTask: Codable {
    let name: String
    let label: String
    let kind: String
    let schedule: String
    let plistPath: String
    let contentSHA256: String
}

private func manifestURL(homeDirectory: URL) -> URL {
    homeDirectory
        .appendingPathComponent("Library/Application Support/LaunchMate", isDirectory: true)
        .appendingPathComponent("managed-tasks.json")
}

private func createLaunchAgentsDirectory(at url: URL, homeDirectory: URL) throws {
    try rejectSymlinks(
        below: homeDirectory,
        pathComponents: ["Library", "LaunchAgents"]
    )
    do {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    } catch {
        throw LaunchMateOperationError(
            "Failed to create LaunchAgents directory at '\(url.path)': \(error.localizedDescription)"
        )
    }
}

private func rejectSymlinks(below homeDirectory: URL, pathComponents: [String]) throws {
    var url = homeDirectory
    for component in pathComponents {
        url.appendPathComponent(component)
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        } catch {
            guard !FileManager.default.fileExists(atPath: url.path) else {
                throw error
            }
            return
        }
        guard attributes[.type] as? FileAttributeType != .typeSymbolicLink else {
            throw LaunchMateSecurityError(
                "Refusing symbolic link at '\(url.path)'; expected a regular file or directory."
            )
        }
    }
}

private func loadManagedTasks(homeDirectory: URL) throws -> [ManagedTask] {
    let url = manifestURL(homeDirectory: homeDirectory)
    try rejectSymlinks(
        below: homeDirectory,
        pathComponents: [
            "Library",
            "Application Support",
            "LaunchMate",
            "managed-tasks.json",
        ]
    )
    guard FileManager.default.fileExists(atPath: url.path) else { return [] }
    do {
        return try JSONDecoder().decode([ManagedTask].self, from: Data(contentsOf: url))
    } catch {
        throw LaunchMateOperationError(
            "Failed to read manifest at '\(url.path)': \(error.localizedDescription)"
        )
    }
}

private func saveManagedTask(
    _ task: ManagedTask,
    plistURL: URL,
    homeDirectory: URL
) throws {
    do {
        var tasks = try loadManagedTasks(homeDirectory: homeDirectory)
        tasks.append(task)
        try writeManagedTasks(tasks, homeDirectory: homeDirectory)
    } catch {
        let manifestError = error
        do {
            try FileManager.default.removeItem(at: plistURL)
        } catch {
            throw LaunchMateOperationError(
                "Failed to save task manifest and roll back plist at '\(plistURL.path)': "
                    + "\(manifestError.localizedDescription); \(error.localizedDescription)"
            )
        }
        throw manifestError
    }
}

private func listManagedTasks(homeDirectory: URL) throws -> String {
    try loadManagedTasks(homeDirectory: homeDirectory)
        .sorted { $0.name < $1.name }
        .map { "\($0.name)\t\($0.kind)\t\($0.schedule)\n" }
        .joined()
}

private func managedTask(named name: String, homeDirectory: URL) throws -> ManagedTask {
    try validateTaskName(name)
    guard let task = try loadManagedTasks(homeDirectory: homeDirectory)
        .first(where: { $0.name == name })
    else {
        throw LaunchMateSecurityError("Task '\(name)' is not managed by LaunchMate.")
    }
    let expectedLabel = "dev.launchmate.\(name)"
    guard task.label == expectedLabel else {
        throw LaunchMateSecurityError("Task '\(name)' has an invalid label.")
    }
    let expectedPlistPath = homeDirectory
        .appendingPathComponent("Library/LaunchAgents/\(expectedLabel).plist")
        .path
    guard task.plistPath == expectedPlistPath else {
        throw LaunchMateSecurityError("Task '\(name)' has an invalid plist path.")
    }
    try rejectSymlinks(
        below: homeDirectory,
        pathComponents: ["Library", "LaunchAgents", "\(expectedLabel).plist"]
    )
    let attributes = try FileManager.default.attributesOfItem(atPath: expectedPlistPath)
    guard attributes[.type] as? FileAttributeType == .typeRegular else {
        throw LaunchMateSecurityError("Task '\(name)' plist is not a regular file.")
    }
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: task.plistPath)) else {
        throw LaunchMateSecurityError("Task '\(name)' changed outside LaunchMate and is now read-only.")
    }
    guard sha256Hex(data) == task.contentSHA256 else {
        throw LaunchMateSecurityError("Task '\(name)' changed outside LaunchMate and is now read-only.")
    }
    guard
        let plist = try? PropertyListSerialization.propertyList(from: data, format: nil)
            as? [String: Any],
        plist["Label"] as? String == expectedLabel
    else {
        throw LaunchMateSecurityError("Task '\(name)' has an invalid plist Label.")
    }
    return task
}

private func rollbackAddedTask(named name: String, homeDirectory: URL) throws {
    let task = try managedTask(named: name, homeDirectory: homeDirectory)
    try deleteManagedTask(task, homeDirectory: homeDirectory)
}

private func deleteManagedTask(_ task: ManagedTask, homeDirectory: URL) throws {
    let plistURL = URL(fileURLWithPath: task.plistPath)
    let stagedURL = plistURL.deletingLastPathComponent().appendingPathComponent(
        ".\(plistURL.lastPathComponent).launchmate-removing-\(UUID().uuidString)"
    )
    let originalTasks: [ManagedTask]
    do {
        originalTasks = try loadManagedTasks(homeDirectory: homeDirectory)
    } catch {
        throw LaunchMateRemovalError(
            isCommitted: false,
            description: "Failed to prepare removal for '\(plistURL.path)': \(error.localizedDescription)"
        )
    }

    do {
        try FileManager.default.moveItem(at: plistURL, to: stagedURL)
    } catch {
        throw LaunchMateRemovalError(
            isCommitted: false,
            description: "Failed to stage plist from '\(plistURL.path)' to '\(stagedURL.path)': "
                + error.localizedDescription
        )
    }
    do {
        try writeManagedTasks(
            originalTasks.filter { $0.name != task.name },
            homeDirectory: homeDirectory
        )
    } catch {
        let manifestError = error
        do {
            try FileManager.default.moveItem(at: stagedURL, to: plistURL)
        } catch {
            throw LaunchMateRemovalError(
                isCommitted: false,
                description: "Failed to update manifest and restore '\(stagedURL.path)' to "
                    + "'\(plistURL.path)': \(manifestError.localizedDescription); "
                    + error.localizedDescription
            )
        }
        throw LaunchMateRemovalError(
            isCommitted: false,
            description: "Failed to update manifest; restored plist at '\(plistURL.path)': "
                + manifestError.localizedDescription
        )
    }

    do {
        try FileManager.default.removeItem(at: stagedURL)
    } catch {
        throw LaunchMateRemovalError(
            isCommitted: true,
            description: "Task removal committed, but failed to clean staged plist at "
                + "'\(stagedURL.path)': \(error.localizedDescription)"
        )
    }
}

private func writeManagedTasks(_ tasks: [ManagedTask], homeDirectory: URL) throws {
    let url = manifestURL(homeDirectory: homeDirectory)
    try rejectSymlinks(
        below: homeDirectory,
        pathComponents: [
            "Library",
            "Application Support",
            "LaunchMate",
            "managed-tasks.json",
        ]
    )
    do {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try JSONEncoder().encode(tasks).write(to: url, options: .atomic)
    } catch {
        throw LaunchMateOperationError(
            "Failed to write manifest at '\(url.path)': \(error.localizedDescription)"
        )
    }
}

private struct LaunchMateSecurityError: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}

private struct LaunchMateOperationError: LocalizedError {
    let errorDescription: String?

    init(_ description: String) {
        errorDescription = description
    }
}

private struct LaunchMateRemovalError: LocalizedError {
    let isCommitted: Bool
    let errorDescription: String?

    init(isCommitted: Bool, description: String) {
        self.isCommitted = isCommitted
        errorDescription = description
    }
}

private func subcommandHelpMessage(arguments: [String]) -> String? {
    if arguments == ["help", "timer", "add"] || arguments == ["timer", "add", "--help"] {
        return LaunchMateCommand.fullMessage(
            for: CleanExit.helpRequest(TimerAddCommand.self),
            columns: 80
        )
    }
    if arguments == ["help", "startup", "add"] || arguments == ["startup", "add", "--help"] {
        return LaunchMateCommand.fullMessage(
            for: CleanExit.helpRequest(StartupAddCommand.self),
            columns: 80
        )
    }

    let name: String?
    if arguments.count == 2, arguments[0] == "help" {
        name = arguments[1]
    } else if arguments.count == 2, arguments[1] == "--help" {
        name = arguments[0]
    } else {
        name = nil
    }

    switch name {
    case "timer":
        return LaunchMateCommand.fullMessage(
            for: CleanExit.helpRequest(TimerCommand.self),
            columns: 80
        )
    case "startup":
        return LaunchMateCommand.fullMessage(
            for: CleanExit.helpRequest(StartupCommand.self),
            columns: 80
        )
    default:
        return nil
    }
}

private func sha256Hex(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
