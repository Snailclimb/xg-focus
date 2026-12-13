// Run from the repository root with swift scripts/install-local.swift.
import AppKit
import Darwin

let files = FileManager.default
let bundleID = "com.snailclimb.EyePomo"
let installed = URL(fileURLWithPath: "/Applications/EyePomo.app")
let product = URL(fileURLWithPath: "build/LocalInstall/Build/Products/Release/EyePomo.app")

func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data("EyePomo: \(message)\n".utf8))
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

func checkStopped() {
    if !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty {
        stop("Quit EyePomo from its menu before updating.")
    }
}

func inspect(_ app: URL) throws -> (version: String, build: Int) {
    let info = app.appendingPathComponent("Contents/Info.plist")
    guard info.resolvingSymlinksInPath() == info.standardizedFileURL,
          let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: info),
              format: nil) as? [String: Any],
          plist["CFBundleIdentifier"] as? String == bundleID,
          plist["CFBundleExecutable"] as? String == "EyePomo",
          let version = plist["CFBundleShortVersionString"] as? String,
          let number = plist["CFBundleVersion"] as? String, let build = Int(number)
    else { stop("Unexpected app at \(app.path)") }
    return (version, build)
}

func verify(_ app: URL) throws {
    try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])
}

func swapContents() throws {
    // Preserve the installed app's path and directory for the existing login item.
    // The swap is atomic and leaves both bundles intact on failure.
    if renamex_np(product.appendingPathComponent("Contents").path,
                  installed.appendingPathComponent("Contents").path, UInt32(RENAME_SWAP)) != 0 {
        throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }
}

do {
    checkStopped()
    try run("/usr/bin/xcodebuild", ["-project", "EyePomo.xcodeproj", "-scheme", "EyePomo",
        "-configuration", "Release", "-destination", "generic/platform=macOS",
        "-derivedDataPath", "build/LocalInstall", "build", "-quiet"])
    let candidate = try inspect(product)
    try verify(product)
    try run(product.appendingPathComponent("Contents/MacOS/EyePomo").path, ["--run-ui-diagnostics"])
    checkStopped()
    if files.fileExists(atPath: installed.path) {
        let current = try inspect(installed)
        guard candidate.build >= current.build,
              candidate.version.compare(current.version, options: .numeric) != .orderedAscending
        else { stop("Refusing to downgrade \(current.version) to \(candidate.version).") }
        try swapContents()
        do {
            try verify(installed)
        } catch {
            try swapContents()
            throw error
        }
        // This is now the old bundle. Keep it recoverable outside application search.
        try files.trashItem(at: product, resultingItemURL: nil)
    } else {
        try files.moveItem(at: product, to: installed)
    }
    try run("/usr/bin/open", [installed.path])
    print("Installed EyePomo \(candidate.version) (\(candidate.build)) at \(installed.path)")
} catch {
    stop(error.localizedDescription)
}
