import CryptoKit
import Foundation
import XCTest
@testable import LaunchMateCore

final class LaunchMateApplicationTests: XCTestCase {
    func testTimerAddCreatesHourlyLaunchAgent() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }

        let result = LaunchMateApplication.run(
            arguments: ["timer", "add", "speedtest", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 0, result.standardError)
        guard result.exitCode == 0 else { return }

        let plistURL = homeDirectory
            .appendingPathComponent("Library/LaunchAgents/dev.launchmate.speedtest.plist")
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )

        XCTAssertEqual(plist["Label"] as? String, "dev.launchmate.speedtest")
        XCTAssertEqual(plist["ProgramArguments"] as? [String], ["/usr/bin/true"])
        XCTAssertEqual(plist["StartInterval"] as? Int, 3_600)
    }

    func testStartupAddCreatesRunAtLoadLaunchAgent() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }

        let result = LaunchMateApplication.run(
            arguments: ["startup", "add", "telegram-report", "--", "/usr/bin/true", "--send"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 0, result.standardError)
        guard result.exitCode == 0 else { return }

        let plistURL = homeDirectory
            .appendingPathComponent("Library/LaunchAgents/dev.launchmate.telegram-report.plist")
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )

        XCTAssertEqual(plist["Label"] as? String, "dev.launchmate.telegram-report")
        XCTAssertEqual(plist["ProgramArguments"] as? [String], ["/usr/bin/true", "--send"])
        XCTAssertEqual(plist["RunAtLoad"] as? Bool, true)
        XCTAssertNil(plist["StartInterval"])
    }

    func testTimerAddSupportsMinuteIntervals() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }

        let result = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "15m", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 0, result.standardError)
        guard result.exitCode == 0 else { return }

        let plistURL = homeDirectory
            .appendingPathComponent("Library/LaunchAgents/dev.launchmate.sync.plist")
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )

        XCTAssertEqual(plist["StartInterval"] as? Int, 900)
    }

    func testTimerAddRejectsUnsafeTaskName() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }

        let result = LaunchMateApplication.run(
            arguments: ["timer", "add", "../other", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 2)
        XCTAssertTrue(result.standardError.contains("Task name"))
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: homeDirectory.appendingPathComponent("Library/other.plist").path
            )
        )
    }

    func testListShowsManagedTimer() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }

        _ = LaunchMateApplication.run(
            arguments: ["timer", "add", "speedtest", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        let result = LaunchMateApplication.run(
            arguments: ["list"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 0, result.standardError)
        XCTAssertEqual(result.standardOutput, "speedtest\ttimer\t1h\n")
    }

    func testListShowsManagedStartupTask() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }

        _ = LaunchMateApplication.run(
            arguments: ["startup", "add", "report", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        let result = LaunchMateApplication.run(
            arguments: ["list"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 0, result.standardError)
        XCTAssertEqual(result.standardOutput, "report\tstartup\tlogin\n")
    }

    func testTimerAddBootstrapsLaunchAgent() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        var launchctlArguments: [String] = []

        let result = LaunchMateApplication.run(
            arguments: ["timer", "add", "speedtest", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: {
                launchctlArguments = $0
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 0, result.standardError)
        XCTAssertEqual(
            launchctlArguments,
            [
                "bootstrap",
                "gui/\(getuid())",
                homeDirectory
                    .appendingPathComponent("Library/LaunchAgents/dev.launchmate.speedtest.plist")
                    .path,
            ]
        )
    }

    func testStartupAddBootstrapsLaunchAgent() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        var launchctlArguments: [String] = []

        let result = LaunchMateApplication.run(
            arguments: ["startup", "add", "report", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: {
                launchctlArguments = $0
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 0, result.standardError)
        XCTAssertEqual(
            launchctlArguments,
            [
                "bootstrap",
                "gui/\(getuid())",
                homeDirectory
                    .appendingPathComponent("Library/LaunchAgents/dev.launchmate.report.plist")
                    .path,
            ]
        )
    }

    func testBootstrapFailureRollsBackTaskAndAllowsRetry() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        let arguments = [
            "timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true",
        ]

        let failedResult = LaunchMateApplication.run(
            arguments: arguments,
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 9 }
        )
        let plistExistsAfterFailure = FileManager.default.fileExists(
            atPath: homeDirectory
                .appendingPathComponent("Library/LaunchAgents/dev.launchmate.sync.plist")
                .path
        )
        let listAfterFailure = LaunchMateApplication.run(
            arguments: ["list"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        let retryResult = LaunchMateApplication.run(
            arguments: arguments,
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(failedResult.exitCode, 5)
        XCTAssertFalse(plistExistsAfterFailure)
        XCTAssertEqual(listAfterFailure.standardOutput, "")
        XCTAssertEqual(retryResult.exitCode, 0, retryResult.standardError)
    }

    func testAddDoesNotOverwriteExistingTask() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }

        _ = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        let result = LaunchMateApplication.run(
            arguments: ["startup", "add", "sync", "--", "/usr/bin/false"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 2)

        let plistURL = homeDirectory
            .appendingPathComponent("Library/LaunchAgents/dev.launchmate.sync.plist")
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        XCTAssertEqual(plist["ProgramArguments"] as? [String], ["/usr/bin/true"])
    }

    func testRunKickstartsManagedTask() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }

        _ = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        var launchctlArguments: [String] = []
        let result = LaunchMateApplication.run(
            arguments: ["run", "sync"],
            homeDirectory: homeDirectory,
            runLaunchctl: {
                launchctlArguments = $0
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 0, result.standardError)
        XCTAssertEqual(
            launchctlArguments,
            ["kickstart", "gui/\(getuid())/dev.launchmate.sync"]
        )
    }

    func testRunRejectsTaskWhosePlistChangedOutsideLaunchMate() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }

        _ = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        let plistURL = homeDirectory
            .appendingPathComponent("Library/LaunchAgents/dev.launchmate.sync.plist")
        try Data("changed".utf8).write(to: plistURL)
        var launchctlWasCalled = false

        let result = LaunchMateApplication.run(
            arguments: ["run", "sync"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 4)
        XCTAssertFalse(launchctlWasCalled)
        XCTAssertTrue(result.standardError.contains("changed outside LaunchMate"))
    }

    func testRunRejectsManifestPlistPathThatDoesNotMatchTaskName() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        _ = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        let plistURL = homeDirectory
            .appendingPathComponent("Library/LaunchAgents/dev.launchmate.sync.plist")
        let forgedPlistURL = homeDirectory.appendingPathComponent("forged.plist")
        try FileManager.default.copyItem(at: plistURL, to: forgedPlistURL)
        let manifestURL = homeDirectory
            .appendingPathComponent("Library/Application Support/LaunchMate/managed-tasks.json")
        var manifest = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL)) as? [[String: Any]]
        )
        manifest[0]["plistPath"] = forgedPlistURL.path
        try JSONSerialization.data(withJSONObject: manifest).write(to: manifestURL, options: .atomic)
        var launchctlWasCalled = false

        let result = LaunchMateApplication.run(
            arguments: ["run", "sync"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 4)
        XCTAssertFalse(launchctlWasCalled)
        XCTAssertTrue(result.standardError.contains("plist path"))
    }

    func testRunRejectsManifestLabelThatDoesNotMatchTaskName() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        _ = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        let manifestURL = homeDirectory
            .appendingPathComponent("Library/Application Support/LaunchMate/managed-tasks.json")
        var manifest = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL)) as? [[String: Any]]
        )
        manifest[0]["label"] = "dev.launchmate.forged"
        try JSONSerialization.data(withJSONObject: manifest).write(to: manifestURL, options: .atomic)
        var launchctlWasCalled = false

        let result = LaunchMateApplication.run(
            arguments: ["run", "sync"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 4)
        XCTAssertFalse(launchctlWasCalled)
        XCTAssertTrue(result.standardError.contains("label"))
    }

    func testRunRejectsPlistLabelThatDoesNotMatchTaskName() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        _ = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        let plistURL = homeDirectory
            .appendingPathComponent("Library/LaunchAgents/dev.launchmate.sync.plist")
        var plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(
                from: Data(contentsOf: plistURL),
                format: nil
            ) as? [String: Any]
        )
        plist["Label"] = "dev.launchmate.forged"
        let plistData = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try plistData.write(to: plistURL, options: .atomic)
        let manifestURL = homeDirectory
            .appendingPathComponent("Library/Application Support/LaunchMate/managed-tasks.json")
        var manifest = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL)) as? [[String: Any]]
        )
        manifest[0]["contentSHA256"] = SHA256.hash(data: plistData)
            .map { String(format: "%02x", $0) }
            .joined()
        try JSONSerialization.data(withJSONObject: manifest).write(to: manifestURL, options: .atomic)
        var launchctlWasCalled = false

        let result = LaunchMateApplication.run(
            arguments: ["run", "sync"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 4)
        XCTAssertFalse(launchctlWasCalled)
        XCTAssertTrue(result.standardError.contains("plist Label"))
    }

    func testRunRejectsSymlinkedPlist() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        _ = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        let plistURL = homeDirectory
            .appendingPathComponent("Library/LaunchAgents/dev.launchmate.sync.plist")
        let targetURL = homeDirectory.appendingPathComponent("actual.plist")
        try FileManager.default.moveItem(at: plistURL, to: targetURL)
        try FileManager.default.createSymbolicLink(at: plistURL, withDestinationURL: targetURL)
        var launchctlWasCalled = false

        let result = LaunchMateApplication.run(
            arguments: ["run", "sync"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 4)
        XCTAssertFalse(launchctlWasCalled)
        XCTAssertTrue(result.standardError.contains("regular file"))
    }

    func testAddRejectsSymlinkedLaunchAgentsDirectory() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let externalDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: homeDirectory)
            try? FileManager.default.removeItem(at: externalDirectory)
        }
        let libraryURL = homeDirectory.appendingPathComponent("Library", isDirectory: true)
        try FileManager.default.createDirectory(at: libraryURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: externalDirectory,
            withIntermediateDirectories: true
        )
        try FileManager.default.createSymbolicLink(
            at: libraryURL.appendingPathComponent("LaunchAgents"),
            withDestinationURL: externalDirectory
        )
        var launchctlWasCalled = false

        let result = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 4)
        XCTAssertFalse(launchctlWasCalled)
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: externalDirectory
                    .appendingPathComponent("dev.launchmate.sync.plist")
                    .path
            )
        )
    }

    func testListAndLifecycleRejectSymlinkedManifestWithoutModifyingTarget() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        let manifestURL = homeDirectory
            .appendingPathComponent("Library/Application Support/LaunchMate/managed-tasks.json")
        try FileManager.default.createDirectory(
            at: manifestURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let targetURL = homeDirectory.appendingPathComponent("external-manifest.json")
        let targetData = Data("[]".utf8)
        try targetData.write(to: targetURL)
        try FileManager.default.createSymbolicLink(
            at: manifestURL,
            withDestinationURL: targetURL
        )
        var launchctlWasCalled = false

        let listResult = LaunchMateApplication.run(
            arguments: ["list"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )
        let lifecycleResult = LaunchMateApplication.run(
            arguments: ["run", "sync"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )

        XCTAssertEqual(listResult.exitCode, 4)
        XCTAssertEqual(lifecycleResult.exitCode, 4)
        XCTAssertTrue(listResult.standardError.contains("symbolic link"))
        XCTAssertTrue(lifecycleResult.standardError.contains("symbolic link"))
        XCTAssertFalse(launchctlWasCalled)
        XCTAssertEqual(try Data(contentsOf: targetURL), targetData)
    }

    func testDisableDisablesManagedTask() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        _ = LaunchMateApplication.run(
            arguments: ["startup", "add", "report", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        var launchctlArguments: [String] = []

        let result = LaunchMateApplication.run(
            arguments: ["disable", "report"],
            homeDirectory: homeDirectory,
            runLaunchctl: {
                launchctlArguments = $0
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 0, result.standardError)
        XCTAssertEqual(
            launchctlArguments,
            ["disable", "gui/\(getuid())/dev.launchmate.report"]
        )
    }

    func testEnableEnablesManagedTask() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        _ = LaunchMateApplication.run(
            arguments: ["startup", "add", "report", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        var launchctlArguments: [String] = []

        let result = LaunchMateApplication.run(
            arguments: ["enable", "report"],
            homeDirectory: homeDirectory,
            runLaunchctl: {
                launchctlArguments = $0
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 0, result.standardError)
        XCTAssertEqual(
            launchctlArguments,
            ["enable", "gui/\(getuid())/dev.launchmate.report"]
        )
    }

    func testRemoveBootsOutAndDeletesManagedTask() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        _ = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        var launchctlArguments: [String] = []

        let result = LaunchMateApplication.run(
            arguments: ["remove", "sync"],
            homeDirectory: homeDirectory,
            runLaunchctl: {
                launchctlArguments = $0
                return 0
            }
        )
        let listResult = LaunchMateApplication.run(
            arguments: ["list"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 0, result.standardError)
        XCTAssertEqual(
            launchctlArguments,
            ["bootout", "gui/\(getuid())/dev.launchmate.sync"]
        )
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: homeDirectory
                    .appendingPathComponent("Library/LaunchAgents/dev.launchmate.sync.plist")
                    .path
            )
        )
        XCTAssertEqual(listResult.standardOutput, "")
    }

    func testHelpIsASuccessfulCommand() {
        let result = LaunchMateApplication.run(
            arguments: ["--help"],
            homeDirectory: URL(fileURLWithPath: "/tmp"),
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 0)
        XCTAssertTrue(result.standardOutput.contains("USAGE: launchmate"))
        XCTAssertTrue(
            result.standardOutput.contains("Create and manage user launchd timer and login tasks.")
        )
        XCTAssertTrue(result.standardOutput.contains("List LaunchMate-managed tasks and their schedules."))
        XCTAssertEqual(result.standardError, "")
    }

    func testVersionIsASuccessfulCommand() {
        var launchctlWasCalled = false
        let result = LaunchMateApplication.run(
            arguments: ["--version"],
            homeDirectory: URL(fileURLWithPath: "/tmp"),
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 0)
        XCTAssertEqual(result.standardOutput, "0.1.0\n")
        XCTAssertEqual(result.standardError, "")
        XCTAssertFalse(launchctlWasCalled)
    }

    func testAddRejectsMissingCommand() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        var launchctlWasCalled = false

        let result = LaunchMateApplication.run(
            arguments: ["timer", "add", "empty", "--every", "1h"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 2)
        XCTAssertTrue(result.standardError.contains("Missing expected argument"))
        XCTAssertFalse(launchctlWasCalled)
    }

    func testSubcommandHelpIsASuccessfulCommand() {
        let result = LaunchMateApplication.run(
            arguments: ["help", "timer"],
            homeDirectory: URL(fileURLWithPath: "/tmp"),
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 0)
        XCTAssertTrue(result.standardOutput.contains("USAGE: launchmate timer"))
        XCTAssertTrue(result.standardOutput.contains("Manage tasks that run at a fixed interval."))
        XCTAssertEqual(result.standardError, "")
    }

    func testRunRejectsUnmanagedTask() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        var launchctlWasCalled = false

        let result = LaunchMateApplication.run(
            arguments: ["run", "foreign"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 4)
        XCTAssertFalse(launchctlWasCalled)
        XCTAssertTrue(result.standardError.contains("not managed by LaunchMate"))
    }

    func testNestedSubcommandHelpIsASuccessfulCommand() {
        let result = LaunchMateApplication.run(
            arguments: ["help", "timer", "add"],
            homeDirectory: URL(fileURLWithPath: "/tmp"),
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 0)
        XCTAssertTrue(result.standardOutput.contains("USAGE: launchmate timer add"))
        XCTAssertTrue(result.standardOutput.contains("Intervals use the suffixes s, m, h, and d"))
        XCTAssertEqual(result.standardError, "")
    }

    func testStartupAddHelpIsASuccessfulCommand() {
        let result = LaunchMateApplication.run(
            arguments: ["startup", "add", "--help"],
            homeDirectory: URL(fileURLWithPath: "/tmp"),
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 0)
        XCTAssertTrue(result.standardOutput.contains("USAGE: launchmate startup add"))
        XCTAssertTrue(result.standardOutput.contains("The created LaunchAgent uses RunAtLoad"))
        XCTAssertEqual(result.standardError, "")
    }

    func testRemoveKeepsTaskWhenBootoutFails() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        _ = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        let result = LaunchMateApplication.run(
            arguments: ["remove", "sync"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 9 }
        )
        let listResult = LaunchMateApplication.run(
            arguments: ["list"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 5)
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: homeDirectory
                    .appendingPathComponent("Library/LaunchAgents/dev.launchmate.sync.plist")
                    .path
            )
        )
        XCTAssertEqual(listResult.standardOutput, "sync\ttimer\t1h\n")
    }

    func testRemoveRestoresRuntimeAfterLocalFailureAndCanRetry() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let launchAgentsDirectory = homeDirectory
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        let manifestDirectory = homeDirectory
            .appendingPathComponent("Library/Application Support/LaunchMate", isDirectory: true)
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o700],
                ofItemAtPath: manifestDirectory.path
            )
            try? FileManager.default.removeItem(at: homeDirectory)
        }
        _ = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        var firstLaunchctlCalls: [[String]] = []

        let result = LaunchMateApplication.run(
            arguments: ["remove", "sync"],
            homeDirectory: homeDirectory,
            runLaunchctl: { arguments in
                firstLaunchctlCalls.append(arguments)
                if arguments.first == "bootout" {
                    try! FileManager.default.setAttributes(
                        [.posixPermissions: 0o500],
                        ofItemAtPath: manifestDirectory.path
                    )
                }
                return 0
            }
        )
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: manifestDirectory.path
        )
        let listResult = LaunchMateApplication.run(
            arguments: ["list"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )
        let plistPath = launchAgentsDirectory
            .appendingPathComponent("dev.launchmate.sync.plist")
            .path
        let plistExistsBeforeRetry = FileManager.default.fileExists(atPath: plistPath)
        var retryLaunchctlCalls: [[String]] = []
        let retryResult = LaunchMateApplication.run(
            arguments: ["remove", "sync"],
            homeDirectory: homeDirectory,
            runLaunchctl: { arguments in
                retryLaunchctlCalls.append(arguments)
                return 0
            }
        )
        let listAfterRetry = LaunchMateApplication.run(
            arguments: ["list"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 5)
        XCTAssertEqual(
            firstLaunchctlCalls,
            [
                ["bootout", "gui/\(getuid())/dev.launchmate.sync"],
                ["bootstrap", "gui/\(getuid())", plistPath],
            ]
        )
        XCTAssertTrue(result.standardError.contains(plistPath))
        XCTAssertTrue(plistExistsBeforeRetry)
        XCTAssertEqual(listResult.standardOutput, "sync\ttimer\t1h\n")
        XCTAssertEqual(retryResult.exitCode, 0, retryResult.standardError)
        XCTAssertEqual(
            retryLaunchctlCalls,
            [["bootout", "gui/\(getuid())/dev.launchmate.sync"]]
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: plistPath))
        XCTAssertEqual(listAfterRetry.standardOutput, "")
    }

    func testListReportsMalformedManifestAsOperationalFailure() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        let manifestURL = homeDirectory
            .appendingPathComponent("Library/Application Support/LaunchMate/managed-tasks.json")
        try FileManager.default.createDirectory(
            at: manifestURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("{".utf8).write(to: manifestURL)

        let result = LaunchMateApplication.run(
            arguments: ["list"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 5)
        XCTAssertTrue(result.standardError.contains("read manifest"))
        XCTAssertTrue(result.standardError.contains(manifestURL.path))
    }

    func testAddReportsFileSystemFailureWithOperationAndPath() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        try FileManager.default.createDirectory(at: homeDirectory, withIntermediateDirectories: true)
        try Data().write(to: homeDirectory.appendingPathComponent("Library"))
        let launchAgentsPath = homeDirectory
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
            .path

        let result = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 5)
        XCTAssertTrue(result.standardError.contains("create LaunchAgents directory"))
        XCTAssertTrue(result.standardError.contains(launchAgentsPath))
    }

    func testAddReportsManifestWriteFailureWithOperationAndPath() throws {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        let applicationSupportURL = homeDirectory
            .appendingPathComponent("Library/Application Support", isDirectory: true)
        try FileManager.default.createDirectory(
            at: applicationSupportURL,
            withIntermediateDirectories: true
        )
        try Data().write(to: applicationSupportURL.appendingPathComponent("LaunchMate"))
        let manifestPath = applicationSupportURL
            .appendingPathComponent("LaunchMate/managed-tasks.json")
            .path

        let result = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "1h", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in 0 }
        )

        XCTAssertEqual(result.exitCode, 5)
        XCTAssertTrue(result.standardError.contains("write manifest"))
        XCTAssertTrue(result.standardError.contains(manifestPath))
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: homeDirectory
                    .appendingPathComponent("Library/LaunchAgents/dev.launchmate.sync.plist")
                    .path
            )
        )
    }

    func testTimerAddRejectsInvalidInterval() {
        let homeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: homeDirectory) }
        var launchctlWasCalled = false

        let result = LaunchMateApplication.run(
            arguments: ["timer", "add", "sync", "--every", "0m", "--", "/usr/bin/true"],
            homeDirectory: homeDirectory,
            runLaunchctl: { _ in
                launchctlWasCalled = true
                return 0
            }
        )

        XCTAssertEqual(result.exitCode, 2)
        XCTAssertTrue(result.standardError.contains("positive number"))
        XCTAssertFalse(launchctlWasCalled)
    }
}
