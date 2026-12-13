// Run from the repository root. Pass --relaunch to update a running copy in /Applications.
import AppKit
import Darwin

let files = FileManager.default
let bundleID = "com.snailclimb.EyePomo"
let legacy = URL(fileURLWithPath: "/Applications/EyePomo.app")
let installed = URL(fileURLWithPath: "/Applications/XG Focus.app")
let product = URL(fileURLWithPath: "build/LocalInstall/Build/Products/Release/XG Focus.app")

func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data("XG Focus: \(message)\n".utf8))
    exit(1)
}

func run(_ path: String, _ arguments: [String]) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        throw NSError(domain: path, code: Int(process.terminationStatus))
    }
}

func runningApp(at location: URL?) -> NSRunningApplication? {
    let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
    guard let app = apps.first else { return nil }
    guard CommandLine.arguments.contains("--relaunch"), apps.count == 1,
          let location, app.bundleURL?.path == location.path else {
        stop("Quit XG Focus or EyePomo before updating, or use --relaunch for one installed copy.")
    }
    return app
}

func quitForUpdate(_ current: URL) -> [String] {
    guard let app = runningApp(at: current) else { return [] }
    let start = ProcessInfo.processInfo.systemUptime
    guard app.terminate() else { stop("Could not request a normal quit.") }
    while !app.isTerminated && ProcessInfo.processInfo.systemUptime - start < 15 {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
    }
    guard app.isTerminated, runningApp(at: current) == nil else {
        stop("The installed app is still running. No files were replaced.")
    }
    return ["--args", "--update-start-ms=\(Int64(start * 1_000))"]
}

func inspect(_ app: URL) throws -> (version: String, build: Int) {
    let info = app.appendingPathComponent("Contents/Info.plist")
    guard info.resolvingSymlinksInPath() == info.standardizedFileURL,
          let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: info),
              format: nil) as? [String: Any],
          plist["CFBundleIdentifier"] as? String == bundleID,
          plist["CFBundleExecutable"] as? String == (app == legacy ? "EyePomo" : "XG Focus"),
          let version = plist["CFBundleShortVersionString"] as? String,
          let number = plist["CFBundleVersion"] as? String, let build = Int(number)
    else { stop("Unexpected app at \(app.path)") }
    return (version, build)
}

func verify(_ app: URL) throws {
    try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])
}

func swapContents(of app: URL) throws {
    // Keep the installed directory so existing Finder and login item bookmarks can follow it.
    if renamex_np(product.appendingPathComponent("Contents").path,
                  app.appendingPathComponent("Contents").path, UInt32(RENAME_SWAP)) != 0 {
        throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }
}

func existingApp() -> URL? {
    let candidates = [installed, legacy].filter { files.fileExists(atPath: $0.path) }
    guard candidates.count < 2 else {
        stop("Both XG Focus.app and EyePomo.app exist in /Applications. Keep one before updating.")
    }
    return candidates.first
}

do {
    _ = runningApp(at: existingApp())
    try run("/usr/bin/xcodebuild", ["-project", "XGFocus.xcodeproj", "-scheme", "XGFocus",
        "-configuration", "Release", "-destination", "generic/platform=macOS",
        "-derivedDataPath", "build/LocalInstall", "build", "-quiet"])
    let candidate = try inspect(product)
    try verify(product)
    try run(product.appendingPathComponent("Contents/MacOS/XG Focus").path, ["--run-ui-diagnostics"])
    var launchArguments: [String] = []
    if let app = existingApp() {
        let current = try inspect(app)
        guard candidate.build >= current.build,
              candidate.version.compare(current.version, options: .numeric) != .orderedAscending
        else { stop("Refusing to downgrade \(current.version) to \(candidate.version).") }
        launchArguments = quitForUpdate(app)
        do {
            try swapContents(of: app)
            do {
                try verify(app)
                if app == legacy {
                    try files.moveItem(at: legacy, to: installed)
                }
            } catch {
                try swapContents(of: app)
                throw error
            }
        } catch {
            if !launchArguments.isEmpty {
                try? run("/usr/bin/open", [app.path])
            }
            throw error
        }
        // This is now the old bundle. Keep it recoverable outside application search.
        do {
            try files.trashItem(at: product, resultingItemURL: nil)
        } catch {
            print("Could not move the previous version to Trash: \(product.path)")
        }
        if app == legacy || CommandLine.arguments.contains("--migrate-login-item") {
            do {
                try run(installed.appendingPathComponent("Contents/MacOS/XG Focus").path,
                        ["--migrate-login-item"])
            } catch {
                print("Check Launch at login in XG Focus settings. \(error.localizedDescription)")
            }
        }
    } else {
        _ = runningApp(at: nil)
        try files.moveItem(at: product, to: installed)
    }
    try run("/usr/bin/open", [installed.path] + launchArguments)
    print("Installed XG Focus \(candidate.version) (\(candidate.build)) at \(installed.path)")
} catch {
    stop(error.localizedDescription)
}
