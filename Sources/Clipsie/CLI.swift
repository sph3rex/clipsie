import AppKit

enum CLI {
    static let request = Notification.Name("local.clipsie.cli.request")
    static let reply = Notification.Name("local.clipsie.cli.reply")
    static let bundleIdentifier = "local.clipsie"

    struct Failure: Error {
        let message: String
        var code: Int32 = 1
    }

    static let usage = """
    Usage: clipsie <command>

      show                                 Open the history window
      import <file.json>                   Import a file made with Export (items you have are merged)
      export <file.json> [--all-formats]   Export the history; Clipsie asks you to confirm first
      reload                               Reload config.json and commands.json
      config get [<key>]                   Print one setting, or the whole config.json
      config set <key> <value>             Change a setting and reload; the value is JSON
                                           (50000, true, '["a", "b"]'), plain text counts as a string
      version                              Print the version

    Every setting is described in SETTINGS.md.
    """

    static func run(_ arguments: [String]) -> Int32? {
        guard let command = arguments.first, !command.hasPrefix("-") || ["--version", "--help", "-h"].contains(command) else {
            return nil
        }
        let rest = Array(arguments.dropFirst())
        do {
            switch command {
            case "show", "reload":
                guard rest.isEmpty else { throw Failure(message: usage, code: 64) }
                if try send(["command": command], launching: command == "show") == nil { print("Clipsie isn't running.") }
            case "import":
                guard rest.count == 1 else { throw Failure(message: usage, code: 64) }
                let path = absolutePath(rest[0])
                guard FileManager.default.fileExists(atPath: path) else { throw Failure(message: "No such file: \(path)") }
                print(try send(["command": "import", "path": path], launching: true) ?? "")
            case "export":
                let files = rest.filter { !$0.hasPrefix("--") }
                let flags = rest.filter { $0.hasPrefix("--") }
                guard files.count == 1, flags.allSatisfy({ $0 == "--all-formats" }) else { throw Failure(message: usage, code: 64) }
                let path = absolutePath(files[0])
                var isFolder: ObjCBool = false
                guard FileManager.default.fileExists(atPath: (path as NSString).deletingLastPathComponent, isDirectory: &isFolder),
                      isFolder.boolValue else { throw Failure(message: "No such folder: \((path as NSString).deletingLastPathComponent)") }
                print("Confirm the export in Clipsie…")
                print(try send(["command": "export", "path": path, "allFormats": flags.isEmpty ? "0" : "1"], launching: true) ?? "")
            case "config":
                try config(rest)
            case "version", "--version":
                print("Clipsie " + version)
            case "help", "--help", "-h":
                print(usage)
            default:
                throw Failure(message: "Unknown command “\(command)”.\n\n" + usage, code: 64)
            }
            return 0
        } catch let failure as Failure {
            FileHandle.standardError.write(Data((failure.message + "\n").utf8))
            return failure.code
        } catch {
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            return 1
        }
    }

    private static func config(_ arguments: [String]) throws {
        switch (arguments.first, arguments.count) {
        case ("get"?, 1):
            guard let data = try? Data(contentsOf: AppPaths.config) else { throw Failure(message: "There's no config.json yet: start Clipsie once.") }
            print(String(decoding: data, as: UTF8.self))
        case ("get"?, 2):
            let key = arguments[1]
            guard let fallback = try Config.defaults()[key] else { throw unknownKey(key) }
            let file = (try? JSONSerialization.jsonObject(with: Data(contentsOf: AppPaths.config))) as? [String: Any]
            print(json(file?[key] ?? fallback))
        case ("set"?, 3):
            let key = arguments[1]
            let raw = arguments[2]
            guard let fallback = try Config.defaults()[key] else { throw unknownKey(key) }
            let value = (try? JSONSerialization.jsonObject(with: Data(raw.utf8), options: .fragmentsAllowed)) ?? raw
            do {
                try Config.set(key, to: value)
            } catch is DecodingError {
                throw Failure(message: "\(key) expects a value like \(json(fallback))")
            }
            let reloaded = try send(["command": "reload"], launching: false)
            print("\(key) = \(json(value))" + (reloaded == nil ? "" : " (Clipsie reloaded its settings)"))
        default:
            throw Failure(message: usage, code: 64)
        }
    }

    private static func unknownKey(_ key: String) -> Failure {
        Failure(message: "Unknown setting “\(key)”. See SETTINGS.md, or clipsie config get for the current file.")
    }

    static func json(_ value: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys, .withoutEscapingSlashes])
        else { return "\(value)" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func absolutePath(_ path: String) -> String {
        URL(fileURLWithPath: path).absoluteURL.standardizedFileURL.path
    }

    private static var appURL: URL? {
        if let executable = Bundle.main.executableURL?.resolvingSymlinksInPath() {
            let app = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            if app.pathExtension == "app" { return app }
        }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
    }

    private static var version: String {
        appURL.flatMap { Bundle(url: $0)?.infoDictionary?["CFBundleShortVersionString"] as? String } ?? "(unknown version)"
    }

    private static var isAppRunning: Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .contains { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
    }

    private static func send(_ message: [String: String], launching: Bool) throws -> String? {
        if !isAppRunning {
            guard launching else { return nil }
            guard let appURL else { throw Failure(message: "Can't find Clipsie.app. Open it once, then try again.") }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { _, _ in }
        }
        let id = UUID().uuidString
        final class State {
            var acknowledged = false
            var result: (ok: Bool, message: String)?
        }
        let state = State()
        let center = DistributedNotificationCenter.default()
        let observer = center.addObserver(forName: reply, object: nil, queue: nil) { note in
            guard let info = note.userInfo as? [String: String], info["id"] == id else { return }
            state.acknowledged = true
            if info["done"] == "1" { state.result = (info["ok"] == "1", info["message"] ?? "") }
        }
        defer { center.removeObserver(observer) }
        let deadline = Date().addingTimeInterval(20)
        var nextPost = Date.distantPast
        while state.result == nil {
            if !state.acknowledged {
                guard Date() < deadline else { throw Failure(message: "Clipsie didn't answer. Is it running?") }
                if Date() >= nextPost {
                    center.postNotificationName(request, object: nil, userInfo: message.merging(["id": id]) { $1 }, deliverImmediately: true)
                    nextPost = Date().addingTimeInterval(1)
                }
            }
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.1))
        }
        guard let result = state.result, result.ok else { throw Failure(message: state.result?.message ?? "") }
        return result.message
    }

    static func answer(_ id: String, done: Bool, ok: Bool = true, message: String = "") {
        DistributedNotificationCenter.default().postNotificationName(reply, object: nil, userInfo: [
            "id": id, "done": done ? "1" : "0", "ok": ok ? "1" : "0", "message": message,
        ], deliverImmediately: true)
    }
}
