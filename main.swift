import AppKit
import Darwin
import Foundation
import Network
import ServiceManagement

// MARK: - Constants

private enum AppConfig {
    static let shortName = "TMB"
    static let fleetBaseURL = "https://fleet-api.prd.na.vn.cloud.tesla.com"
    static let tokenURL = URL(string: "https://fleet-auth.prd.vn.cloud.tesla.com/oauth2/v3/token")!
    static let pollIntervalSeconds: TimeInterval = 15 * 60
    static let timerTickSeconds: TimeInterval = 5
    static let userIdleLimitSeconds: TimeInterval = 5 * 60
    static let tokenRefreshMarginSeconds: TimeInterval = 5 * 60
    static let monthlyHardLimit = 4000
    static let monthlySafetyMargin = 100
    static let monthlySafeCap = monthlyHardLimit - monthlySafetyMargin
    static let requestTimeoutSeconds: TimeInterval = 15
    static let resourceTimeoutSeconds: TimeInterval = 30
    static let loginItemAutoRegistrationAttemptedKey = "loginItemAutoRegistrationAttempted"

    static var configDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("voltmenu", isDirectory: true)
    }

    static var clientFileURL: URL { configDirectory.appendingPathComponent("client.json") }
    static var tokensFileURL: URL { configDirectory.appendingPathComponent("tokens.json") }
    static var stateFileURL: URL { configDirectory.appendingPathComponent("tmb-state.json") }
    static var lockFileURL: URL { configDirectory.appendingPathComponent("tmb.lock") }
    static var activityLogFileURL: URL { configDirectory.appendingPathComponent("tmb-activity.log") }
    static let logRetentionMonths = 3
    static let logPruneIntervalSeconds: TimeInterval = 60 * 60
}

// MARK: - Date Formatting

private enum ISO8601Helper {
    static func parse(_ string: String) -> Date? {
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: string) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: string)
    }

    static func formatWithFractionalSeconds(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }

    static func utcMonthKey(for date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let comps = calendar.dateComponents([.year, .month], from: date)
        let year = comps.year ?? 1970
        let month = comps.month ?? 1
        return String(format: "%04d-%02d", year, month)
    }
}

// MARK: - Models

private struct ClientCredentials: Decodable {
    let client_id: String
    let client_secret: String
}

private struct OAuthTokens: Codable {
    var access_token: String
    var refresh_token: String
    var obtained_at: String
    var expires_in: Double

    enum CodingKeys: String, CodingKey {
        case access_token
        case refresh_token
        case obtained_at
        case expires_in
    }

    init(access_token: String, refresh_token: String, obtained_at: String, expires_in: Double) {
        self.access_token = access_token
        self.refresh_token = refresh_token
        self.obtained_at = obtained_at
        self.expires_in = expires_in
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        access_token = try container.decode(String.self, forKey: .access_token)
        refresh_token = try container.decode(String.self, forKey: .refresh_token)
        obtained_at = try container.decode(String.self, forKey: .obtained_at)
        if let d = try? container.decode(Double.self, forKey: .expires_in) {
            expires_in = d
        } else {
            expires_in = Double(try container.decode(Int.self, forKey: .expires_in))
        }
    }

    func isNearingExpiry(now: Date = Date()) -> Bool {
        guard let obtainedDate = ISO8601Helper.parse(obtained_at) else {
            return true
        }
        let expiryDate = obtainedDate.addingTimeInterval(expires_in)
        return now.addingTimeInterval(AppConfig.tokenRefreshMarginSeconds) >= expiryDate
    }
}

private struct TokenRefreshResponse: Decodable {
    let access_token: String
    let refresh_token: String?
    let expires_in: Double?

    enum CodingKeys: String, CodingKey {
        case access_token
        case refresh_token
        case expires_in
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        access_token = try container.decode(String.self, forKey: .access_token)
        refresh_token = try container.decodeIfPresent(String.self, forKey: .refresh_token)
        if let d = (try? container.decodeIfPresent(Double.self, forKey: .expires_in)) ?? nil {
            expires_in = d
        } else if let i = (try? container.decodeIfPresent(Int.self, forKey: .expires_in)) ?? nil {
            expires_in = Double(i)
        } else {
            expires_in = nil
        }
    }
}

private struct VehiclesResponse: Decodable {
    struct Vehicle: Decodable {
        let vin: String?
    }
    let response: [Vehicle]
}

private struct VehicleDataResponse: Decodable {
    struct Payload: Decodable {
        struct ChargeState: Decodable {
            let battery_level: Int?
            let charging_state: String?
            let timestamp: Int64?
            let charge_limit_soc: Int?
        }
        let charge_state: ChargeState?
    }
    let response: Payload?
}

private struct BatteryReading: Codable, Equatable {
    let batteryLevel: Int
    let chargingState: String
    let timestampMs: Int64
    let chargeLimit: Int?
    let snapshot: Data?
    let sessionStart: Date?

    var isCharging: Bool {
        chargingState == "Charging"
    }

    var measurementDate: Date {
        Date(timeIntervalSince1970: TimeInterval(timestampMs) / 1000.0)
    }
}

private struct RequestLedger: Codable, Equatable {
    var monthKeyUTC: String
    var count: Int
    var highestMonthKeyUTC: String
    var highestTimestampUTC: TimeInterval

    static func initial(now: Date = Date()) -> RequestLedger {
        let key = ISO8601Helper.utcMonthKey(for: now)
        return RequestLedger(
            monthKeyUTC: key,
            count: 0,
            highestMonthKeyUTC: key,
            highestTimestampUTC: now.timeIntervalSince1970
        )
    }
}

private struct PersistedState: Codable {
    var vin: String?
    var lastAttemptAt: TimeInterval?
    var reading: BatteryReading?
    var isStale: Bool
    var isSleeping: Bool
    var lastError: String?
    var ledger: RequestLedger
    var targetMigrationDone: Bool? = nil
    var snapshotMigrationDone: Bool? = nil

    static func initial(now: Date = Date()) -> PersistedState {
        PersistedState(
            vin: nil,
            lastAttemptAt: nil,
            reading: nil,
            isStale: false,
            isSleeping: false,
            lastError: nil,
            ledger: RequestLedger.initial(now: now)
        )
    }
}

private struct UIState {
    let reading: BatteryReading?
    let isStale: Bool
    let isSleeping: Bool
    let lastError: String?
    let monthlyCount: Int
    let stateCorrupt: Bool
}

// MARK: - File I/O & Singleton Lock

private enum FileIOError: Error {
    case directoryCreationFailed
    case writeFailed(Int32)
    case renameFailed(Int32)
}

private enum PrivateFileStore {
    static func ensureConfigDirectory() throws {
        let dir = AppConfig.configDirectory
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: dir.path, isDirectory: &isDir) {
            if !isDir.boolValue {
                throw FileIOError.directoryCreationFailed
            }
            return
        }
        try FileManager.default.createDirectory(
            at: dir,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
    }

    static func writeAtomicallyPrivate(data: Data, to destination: URL) throws {
        try ensureConfigDirectory()
        let dir = destination.deletingLastPathComponent()
        let tempName = ".\(destination.lastPathComponent).tmp.\(UUID().uuidString)"
        let tempURL = dir.appendingPathComponent(tempName)

        let fd = open(tempURL.path, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR)
        if fd < 0 {
            throw FileIOError.writeFailed(errno)
        }

        var writeError: Int32?
        data.withUnsafeBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress else { return }
            var totalWritten = 0
            while totalWritten < rawBuffer.count {
                let written = Darwin.write(fd, baseAddress.advanced(by: totalWritten), rawBuffer.count - totalWritten)
                if written < 0 {
                    if errno == EINTR { continue }
                    writeError = errno
                    break
                }
                totalWritten += written
            }
        }

        if writeError == nil {
            if fsync(fd) != 0 {
                writeError = errno
            }
        }

        _ = Darwin.close(fd)

        if let err = writeError {
            _ = unlink(tempURL.path)
            throw FileIOError.writeFailed(err)
        }

        if rename(tempURL.path, destination.path) != 0 {
            let err = errno
            _ = unlink(tempURL.path)
            throw FileIOError.renameFailed(err)
        }
    }
}

private final class SingletonLock {
    private var fd: Int32 = -1

    func acquire() -> Bool {
        do {
            try PrivateFileStore.ensureConfigDirectory()
        } catch {
            return false
        }
        let path = AppConfig.lockFileURL.path
        let descriptor = open(path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        if descriptor < 0 {
            return false
        }
        if flock(descriptor, LOCK_EX | LOCK_NB) != 0 {
            _ = Darwin.close(descriptor)
            return false
        }
        fd = descriptor
        return true
    }

    deinit {
        if fd >= 0 {
            _ = flock(fd, LOCK_UN)
            _ = Darwin.close(fd)
        }
    }
}

// MARK: - Activity Log

// Local JSON-lines record. Only fixed codes are written: never secrets, identifiers,
// locations, URLs, response bodies or free-form error text. Confined to workerQueue;
// every failure is ignored so logging cannot disturb the app.
private struct ActivityEntry: Codable {
    var time = ""
    var epoch: TimeInterval = 0
    let event: String
    var op: String? = nil
    var trigger: String? = nil
    var kind: String? = nil
    var retry: Bool? = nil
    var result: String? = nil
    var http: Int? = nil
    var reason: String? = nil
}

private final class ActivityLog {
    private var lastPruneAt: TimeInterval?

    func record(_ entry: ActivityEntry, at date: Date = Date()) {
        var entry = entry
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone.current
        entry.time = formatter.string(from: date)
        entry.epoch = date.timeIntervalSince1970
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard var line = try? encoder.encode(entry),
              (try? PrivateFileStore.ensureConfigDirectory()) != nil else { return }
        line.append(0x0A)
        let fd = open(AppConfig.activityLogFileURL.path, O_RDWR | O_APPEND | O_CREAT | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { return }
        defer { _ = Darwin.close(fd) }
        _ = fchmod(fd, S_IRUSR | S_IWUSR)
        // Keep a line cut short by an earlier crash or full disk from swallowing this one.
        var info = stat()
        var last: UInt8 = 0x0A
        if fstat(fd, &info) == 0, info.st_size > 0,
           pread(fd, &last, 1, info.st_size - 1) == 1, last != 0x0A {
            line.insert(0x0A, at: 0)
        }
        line.withUnsafeBytes { buffer in
            _ = Darwin.write(fd, buffer.baseAddress, buffer.count)
        }
    }

    // Drops entries older than three calendar months, at most once per interval.
    func pruneIfDue(now: Date = Date()) {
        let nowEpoch = now.timeIntervalSince1970
        if let last = lastPruneAt, abs(nowEpoch - last) < AppConfig.logPruneIntervalSeconds { return }
        lastPruneAt = nowEpoch
        guard let cutoff = Calendar(identifier: .gregorian)
                .date(byAdding: .month, value: -AppConfig.logRetentionMonths, to: now),
              let data = try? Data(contentsOf: AppConfig.activityLogFileURL) else { return }
        let decoder = JSONDecoder()
        var kept = Data()
        var dropped = false
        for line in data.split(separator: 0x0A) {
            if let entry = try? decoder.decode(ActivityEntry.self, from: Data(line)),
               entry.epoch >= cutoff.timeIntervalSince1970 {
                kept.append(contentsOf: line)
                kept.append(0x0A)
            } else {
                dropped = true
            }
        }
        if dropped {
            try? PrivateFileStore.writeAtomicallyPrivate(data: kept, to: AppConfig.activityLogFileURL)
        }
    }
}

// MARK: - Ephemeral HTTP Client (No Redirects, No Cookies)

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

private enum HTTPClientError: Error {
    case networkFailure
    case invalidResponse

    var code: String {
        switch self {
        case .networkFailure: return "network_error"
        case .invalidResponse: return "invalid_response"
        }
    }
}

private final class EphemeralHTTPClient {
    private let session: URLSession
    private let delegate = NoRedirectDelegate()

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = AppConfig.requestTimeoutSeconds
        config.timeoutIntervalForResource = AppConfig.resourceTimeoutSeconds
        self.session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    }

    func performSync(_ request: URLRequest) -> Result<(Data, HTTPURLResponse), HTTPClientError> {
        let semaphore = DispatchSemaphore(value: 0)
        var outcome: Result<(Data, HTTPURLResponse), HTTPClientError> = .failure(.networkFailure)

        let task = session.dataTask(with: request) { data, response, error in
            defer { semaphore.signal() }
            if error != nil {
                outcome = .failure(.networkFailure)
                return
            }
            guard let httpResponse = response as? HTTPURLResponse else {
                outcome = .failure(.invalidResponse)
                return
            }
            outcome = .success((data ?? Data(), httpResponse))
        }
        task.resume()
        semaphore.wait()
        return outcome
    }
}

// MARK: - Climate Command

private enum ClimateCommand {
    static let helperTimeoutSeconds: TimeInterval = 50
    static let debounceSeconds: TimeInterval = 2

    // Exact-string allowlist. Anything else is rejected.
    static let allowedActions: Set<String> = {
        var actions: Set<String> = [
            "winter", "on", "off", "wheel:0", "wheel:1",
            "auto:0:0", "auto:0:1", "auto:1:0", "auto:1:1"
        ]
        for temp in 16...28 { actions.insert("temp:\(temp)") }
        for limit in 50...100 { actions.insert("charge:\(limit)") }
        for level in 0...3 {
            for seat in 0...5 { actions.insert("heat:\(seat):\(level)") }
            for seat in 0...1 { actions.insert("cool:\(seat):\(level)") }
        }
        return actions
    }()

    // Conservative ledger units: session + command(s).
    static func requestUnits(for action: String) -> Int {
        action == "winter" ? 5 : 2
    }

    // Only turning on: seat heater (level 1...3), front seat cooler (level 1...3),
    // front seat auto mode or the wheel heater.
    static func requiresClimate(_ action: String) -> Bool {
        guard allowedActions.contains(action) else { return false }
        if action == "wheel:1" { return true }
        if action.hasPrefix("auto:") { return action.hasSuffix(":1") }
        return (action.hasPrefix("heat:") || action.hasPrefix("cool:")) && !action.hasSuffix(":0")
    }

    static func isSeatAction(_ action: String) -> Bool {
        action.hasPrefix("heat:") || action.hasPrefix("cool:") || action.hasPrefix("auto:")
    }

    static func isChargeLimitAction(_ action: String) -> Bool {
        action.hasPrefix("charge:") && allowedActions.contains(action)
    }

    struct SeatTarget {
        let seat: Int
        let isCool: Bool
        let level: Int
    }

    // Front seat heat/cool only; these need the seat's current modes.
    static func frontSeatTarget(_ action: String) -> SeatTarget? {
        let parts = action.split(separator: ":")
        guard allowedActions.contains(action), parts.count == 3,
              parts[0] == "heat" || parts[0] == "cool",
              let seat = Int(parts[1]), seat == 0 || seat == 1,
              let level = Int(parts[2]) else { return nil }
        return SeatTarget(seat: seat, isCool: parts[0] == "cool", level: level)
    }

    // A nil field means the vehicle did not report it (treated as not installed).
    struct ClimateSnapshot {
        let isClimateOn: Bool
        let auto: Bool?
        let heat: Int?
        let fan: Int?
    }

    struct SeatPlan: Encodable {
        let autoOff: Bool
        let heatOff: Bool
        let coolOff: Bool

        init(target: SeatTarget, state: ClimateSnapshot) {
            autoOff = state.auto == true
            let heatActive = (state.heat ?? 0) > 0
            let fanActive = (state.fan ?? 0) > 0
            if target.level > 0 {
                heatOff = target.isCool && heatActive
                coolOff = !target.isCool && fanActive
            } else {
                // Off: stop whatever is active, and always send the requested kind if the seat
                // reports it (or reports neither), in case the reading lags behind.
                let neither = state.heat == nil && state.fan == nil
                heatOff = heatActive || (!target.isCool && (state.heat != nil || neither))
                coolOff = fanActive || (target.isCool && (state.fan != nil || neither))
            }
        }

        var stopCount: Int { [autoOff, heatOff, coolOff].filter { $0 }.count }
    }

    static func isValidVIN(_ vin: String) -> Bool {
        let allowed = Set("ABCDEFGHJKLMNPRSTUVWXYZ0123456789".utf8)
        return vin.utf8.count == 17 && vin.utf8.allSatisfy { allowed.contains($0) }
    }

    struct Input: Encodable {
        let action: String
        let vin: String
        let token: String
        let ensureClimate: Bool
        let seatPlan: SeatPlan?
    }

    struct Output: Decodable {
        let ok: Bool
        let message: String
        var partial: Bool? = nil
    }

    // Runs the bundled signed helper exactly once. Secrets go through stdin only.
    static func runHelper(_ input: Input) -> Output {
        let helperURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/TMBClimate")
        guard FileManager.default.isExecutableFile(atPath: helperURL.path),
              let payload = try? JSONEncoder().encode(input) else {
            return Output(ok: false, message: "공조 도우미를 실행할 수 없습니다. 앱을 다시 설치해 주세요.")
        }

        let process = Process()
        let stdinPipe = Pipe()
        let stdoutPipe = Pipe()
        let finished = DispatchSemaphore(value: 0)
        process.executableURL = helperURL
        process.arguments = []
        process.environment = [
            "HOME": FileManager.default.homeDirectoryForCurrentUser.path,
            "PATH": "/usr/bin:/bin"
        ]
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in finished.signal() }

        do {
            try process.run()
        } catch {
            return Output(ok: false, message: "공조 도우미를 시작하지 못했습니다.")
        }

        // A helper that exits early must not raise SIGPIPE in the app.
        let writer = stdinPipe.fileHandleForWriting
        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
        try? writer.write(contentsOf: payload)
        try? writer.close()

        if finished.wait(timeout: .now() + helperTimeoutSeconds) == .timedOut {
            process.terminate()
            if finished.wait(timeout: .now() + 2) == .timedOut {
                _ = kill(process.processIdentifier, SIGKILL)
                _ = finished.wait(timeout: .now() + 2)
            }
            return Output(ok: false, message: "응답 시간이 초과되었습니다. 실행 여부를 차량에서 확인해 주세요.")
        }

        let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        guard data.count <= 8192,
              let output = try? JSONDecoder().decode(Output.self, from: data),
              !output.message.isEmpty,
              process.terminationStatus == 0 || !output.ok else {
            return Output(ok: false, message: "명령 결과를 확인할 수 없습니다. 차량 상태를 확인해 주세요.")
        }
        return output
    }
}

// MARK: - User Presence

// Gates automatic requests only. Reads OS idle time, session/display state and the
// network path; no extra permission is needed, no input content is observed and
// nothing is sent to test connectivity. Mutable state is guarded by `lock`.
private final class UserPresence: @unchecked Sendable {
    private let lock = NSLock()
    private var systemSleeping = false
    // nil until the monitor delivers its first path.
    private var networkAvailable: Bool?
    private let pathMonitor = NWPathMonitor()
    private var observers: [NSObjectProtocol] = []
    // Set once, before any sleep notification can be delivered.
    var onSystemSleep: ((Date) -> Void)?

    // Queried one by one: keyboard, mouse, trackpad and tablet input.
    private static let inputEventTypes: [CGEventType] = [
        .keyDown, .keyUp, .flagsChanged, .mouseMoved, .scrollWheel,
        .leftMouseDown, .leftMouseUp, .leftMouseDragged,
        .rightMouseDown, .rightMouseUp, .rightMouseDragged,
        .otherMouseDown, .otherMouseUp, .otherMouseDragged,
        .tabletPointer, .tabletProximity
    ]

    init() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            self?.setNetworkAvailable(path.status == .satisfied)
        }
        pathMonitor.start(queue: DispatchQueue(label: "com.hanstree.Tesla-MBMB.network", qos: .utility))

        let center = NSWorkspace.shared.notificationCenter
        let changes = [(NSWorkspace.willSleepNotification, true), (NSWorkspace.didWakeNotification, false)]
        for (name, sleeping) in changes {
            observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in
                self?.setSystemSleeping(sleeping)
                if sleeping { self?.onSystemSleep?(Date()) }
            })
        }
    }

    deinit {
        pathMonitor.cancel()
    }

    private func setNetworkAvailable(_ available: Bool) {
        lock.lock()
        defer { lock.unlock() }
        networkAvailable = available
    }

    private func setSystemSleeping(_ sleeping: Bool) {
        lock.lock()
        defer { lock.unlock() }
        systemSleeping = sleeping
    }

    var isPresent: Bool { absenceReason == nil }

    // Fixed code for why automatic requests must pause, or nil when they may run.
    var absenceReason: String? {
        lock.lock()
        let sleeping = systemSleeping
        let network = networkAvailable
        lock.unlock()
        if sleeping { return "system_sleep" }
        guard let online = network else { return "network_unknown" }
        if !online { return "network_offline" }
        if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { return "display_off" }
        // Read live each time, so launching into a locked session is covered too.
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any],
              session["kCGSSessionOnConsoleKey"] as? Bool == true else { return "session_inactive" }
        if session["CGSSessionScreenIsLocked"] as? Bool == true { return "screen_locked" }
        let idle = Self.inputEventTypes
            .map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }
            .min()
        guard let idle = idle, idle < AppConfig.userIdleLimitSeconds else { return "user_idle" }
        return nil
    }
}

// MARK: - Telemetry Controller

private enum BudgetError: Error {
    case corruptState
    case limitReached
    case persistFailed
}

private enum RequestResult<Value> {
    case success(Value)
    case failure(String)
}

private final class TeslaMonitorController {
    private let workerQueue = DispatchQueue(label: "com.hanstree.Tesla-MBMB.worker", qos: .utility)
    private let httpClient = EphemeralHTTPClient()
    private var state: PersistedState
    private var stateCorrupt = false
    private var isFetching = false
    private let presence = UserPresence()
    // Both are confined to workerQueue.
    private var isAutomaticPoll = false
    private var automaticPollSuspended = false
    private let activityLog = ActivityLog()
    private let launchID = Int(Date().timeIntervalSince1970)
    private var operationSequence = 0
    private var operationID: String?
    private var operationTrigger: String?
    private var failureReason: String?
    private var pauseReason: String?
    private var timer: DispatchSourceTimer?
    private let onUIUpdate: (UIState) -> Void

    init(onUIUpdate: @escaping (UIState) -> Void) {
        self.onUIUpdate = onUIUpdate
        self.state = PersistedState.initial()
        loadInitialState()
    }

    func start() {
        workerQueue.async { [weak self] in
            guard let self = self else { return }
            self.activityLog.pruneIfDue()
            self.activityLog.record(ActivityEntry(event: "app_started",
                                                  reason: self.stateCorrupt ? "state_corrupt" : nil))
            self.presence.onSystemSleep = { [weak self] date in
                self?.workerQueue.async {
                    self?.notePresence("system_sleep", at: date)
                }
            }
            self.notePresence(self.presence.absenceReason)
            self.emitUIState()
            self.pollIfDue(trigger: "startup")
            self.startTimer()
        }
    }

    func requestHoverRefresh() {
        workerQueue.async { [weak self] in
            self?.hoverRefreshIfDue()
        }
    }

    // User-initiated only. `completion` is always delivered on the main thread.
    func performCommand(_ action: String, completion: @escaping (String, Bool) -> Void) {
        workerQueue.async { [weak self] in
            guard let self = self else { return }
            let result = self.withOperation("command", trigger: "user_command",
                                            outcome: { $0.success ? "success" : "failure" },
                                            body: { self.executeCommand(action) })
            DispatchQueue.main.async {
                completion(result.message, result.success)
            }
        }
    }

    // `success` is true only when the whole request completed.
    private func executeCommand(_ action: String) -> (message: String, success: Bool) {
        guard ClimateCommand.allowedActions.contains(action) else {
            failureReason = "not_allowed"
            return ("허용되지 않은 명령입니다.", false)
        }
        guard !stateCorrupt else {
            failureReason = "state_corrupt"
            return ("상태 파일 손상 (요청 차단됨)", false)
        }
        guard let vin = state.vin, ClimateCommand.isValidVIN(vin) else {
            failureReason = "vehicle_missing"
            return ("저장된 차량 정보가 없거나 올바르지 않습니다. 차량 조회 후 다시 시도해 주세요.", false)
        }
        guard var tokens = loadTokens(), !tokens.access_token.isEmpty else {
            failureReason = "token_missing"
            return ("인증 토큰이 없습니다. 다시 로그인해 주세요.", false)
        }

        var units = ClimateCommand.requestUnits(for: action)
        let requiresClimate = ClimateCommand.requiresClimate(action)
        let seatTarget = ClimateCommand.frontSeatTarget(action)
        let needsState = requiresClimate || seatTarget != nil
        let needsRefresh = tokens.isNearingExpiry()
        // Reserve room for the fresh climate GET, possible ClimateOn and up to two stop commands.
        let extraUnits = (needsState ? 1 : 0) + (requiresClimate ? 1 : 0) + (seatTarget != nil ? 2 : 0)
        guard remainingRequestBudget() >= units + extraUnits + (needsRefresh ? 1 : 0) else {
            failureReason = "budget_limit"
            return ("월간 요청 안전 한도가 부족해 명령을 보내지 않았습니다.", false)
        }

        if needsRefresh {
            guard let client = loadClientCredentials() else {
                failureReason = "client_config_missing"
                return ("클라이언트 설정 없음", false)
            }
            switch refreshTokens(client: client, current: tokens) {
            case .success(let updated):
                tokens = updated
            case .failure(let message):
                return (message, false)
            }
        }

        var ensureClimate = false
        var seatPlan: ClimateCommand.SeatPlan?
        if needsState {
            switch fetchFreshClimate(vin: vin, seat: seatTarget?.seat, tokens: &tokens) {
            case .failure(let message):
                return ("차량 상태를 확인할 수 없어 시트·핸들 명령을 보내지 않았습니다. (\(message))", false)
            case .success(let snapshot):
                ensureClimate = requiresClimate && !snapshot.isClimateOn
                if let target = seatTarget {
                    let plan = ClimateCommand.SeatPlan(target: target, state: snapshot)
                    seatPlan = plan
                    // Session + stop commands + the target command (none when turning off).
                    units = 1 + plan.stopCount + (target.level > 0 ? 1 : 0)
                }
            }
            if ensureClimate {
                units += 1
            }
            // The GET may have used extra units (401 retry), so check again.
            guard remainingRequestBudget() >= units else {
                failureReason = "budget_limit"
                return ("월간 요청 안전 한도가 부족해 명령을 보내지 않았습니다.", false)
            }
        }

        let result: ClimateCommand.Output
        if let target = seatTarget, target.level == 0, seatPlan?.stopCount == 0 {
            result = ClimateCommand.Output(ok: true, message: "해당 시트에 켜진 기능이 없습니다.")
        } else {
            // Reserve every unit before the helper runs.
            for _ in 0..<units {
                switch reserveRequestSlot() {
                case .failure(.corruptState):
                    return ("상태 파일 손상 (요청 차단됨)", false)
                case .failure(.limitReached):
                    return ("월간 요청 안전 한도 도달", false)
                case .failure(.persistFailed):
                    return ("상태 저장 실패 (요청 차단됨)", false)
                case .success:
                    break
                }
            }

            result = ClimateCommand.runHelper(
                ClimateCommand.Input(action: action, vin: vin, token: tokens.access_token,
                                     ensureClimate: ensureClimate, seatPlan: seatPlan)
            )
            let outcome = result.partial == true ? "partial" : (result.ok ? "success" : "failure")
            recordRequest("vehicle_command", result: outcome)
            if outcome != "success" {
                failureReason = "command_\(outcome)"
            }
        }
        let success = result.ok && result.partial != true
        guard result.ok || result.partial == true else {
            return (result.message, false)
        }

        isFetching = true
        defer {
            isFetching = false
            emitUIState()
        }
        state.lastAttemptAt = Date().timeIntervalSince1970
        guard persistState() else {
            state.lastError = "상태 저장 실패 (요청 차단됨)"
            activityLog.record(ActivityEntry(event: "poll_skipped", op: operationID,
                                             trigger: "after_command", reason: "state_save_failed"))
            return ("\(result.message) (상태 갱신 실패)", success)
        }
        withOperation("poll", trigger: "after_command",
                      outcome: { [unowned self] (_: Void) in self.pollOutcome() },
                      body: { self.performPoll() })
        if let error = state.lastError {
            return ("\(result.message) (상태 갱신 실패: \(error))", success)
        }
        if state.isSleeping {
            return ("\(result.message) (차량 절전 상태로 갱신하지 못했습니다)", success)
        }
        return (result.message, success)
    }

    // Live climate state only: never falls back to the cached snapshot and never wakes the car.
    private func fetchFreshClimate(
        vin: String,
        seat: Int?,
        tokens: inout OAuthTokens
    ) -> RequestResult<ClimateCommand.ClimateSnapshot> {
        guard let client = loadClientCredentials() else {
            failureReason = "client_config_missing"
            return .failure("클라이언트 설정 없음")
        }
        guard let encodedVIN = vin.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "\(AppConfig.fleetBaseURL)/api/1/vehicles/\(encodedVIN)/vehicle_data?endpoints=climate_state") else {
            failureReason = "invalid_address"
            return .failure("잘못된 차량 주소")
        }
        switch authorizedGET(url: url, kind: "climate_state", client: client, tokens: &tokens) {
        case .failure(let message):
            return .failure(message)
        case .success(let (data, response)):
            if response.statusCode == 408 {
                failureReason = "vehicle_sleeping"
                return .failure("차량이 오프라인이거나 절전 상태입니다")
            }
            guard response.statusCode == 200 else {
                failureReason = "http_\(response.statusCode)"
                return .failure("차량 데이터 조회 실패, HTTP \(response.statusCode)")
            }
            guard let root = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
                  let body = root["response"] as? [String: Any],
                  let climate = body["climate_state"] as? [String: Any],
                  let isClimateOn = climate["is_climate_on"] as? Bool,
                  let timestampMs = climate["timestamp"] as? Double else {
                failureReason = "parse_failed"
                return .failure("공조 상태 정보 없음")
            }
            guard abs(Date().timeIntervalSince1970 - timestampMs / 1000.0) <= 300 else {
                failureReason = "stale_data"
                return .failure("공조 상태 정보가 최신이 아닙니다")
            }
            let side = seat.map { $0 == 0 ? "left" : "right" }
            return .success(ClimateCommand.ClimateSnapshot(
                isClimateOn: isClimateOn,
                auto: side.flatMap { climate["auto_seat_climate_\($0)"] as? Bool },
                heat: side.flatMap { climate["seat_heater_\($0)"] as? Int },
                fan: side.flatMap { climate["seat_fan_front_\($0)"] as? Int }
            ))
        }
    }

    // Read-only precheck; mirrors the month rollover rule in reserveRequestSlot().
    private func remainingRequestBudget() -> Int {
        let now = Date()
        let currentMonth = ISO8601Helper.utcMonthKey(for: now)
        let clockRolledBack = (now.timeIntervalSince1970 + 60 < state.ledger.highestTimestampUTC) || (currentMonth < state.ledger.highestMonthKeyUTC)
        let effectiveCount = (!clockRolledBack && currentMonth > state.ledger.highestMonthKeyUTC) ? 0 : state.ledger.count
        return AppConfig.monthlySafeCap - effectiveCount
    }

    private func startTimer() {
        let source = DispatchSource.makeTimerSource(queue: workerQueue)
        source.schedule(deadline: .now() + AppConfig.timerTickSeconds, repeating: AppConfig.timerTickSeconds)
        source.setEventHandler { [weak self] in
            self?.tick()
        }
        source.resume()
        self.timer = source
    }

    // Runs while paused too, so pause changes and log retention stay current.
    private func tick() {
        activityLog.pruneIfDue()
        let resumed = notePresence(presence.absenceReason)
        pollIfDue(trigger: resumed ? "resume" : "timer")
    }

    // Logs only changes of state or reason; returns true when automatic requests just resumed.
    @discardableResult
    private func notePresence(_ reason: String?, at date: Date = Date()) -> Bool {
        guard reason != pauseReason else { return false }
        pauseReason = reason
        activityLog.record(ActivityEntry(event: reason != nil ? "automatic_paused" : "automatic_resumed",
                                         reason: reason), at: date)
        return reason == nil
    }

    // One logical query or command; its requests are logged under the same `op`.
    @discardableResult
    private func withOperation<T>(
        _ name: String,
        trigger: String,
        outcome: (T) -> String,
        body: () -> T
    ) -> T {
        let outer = (operationID, operationTrigger, failureReason)
        operationSequence += 1
        operationID = "\(launchID)-\(operationSequence)"
        operationTrigger = trigger
        failureReason = nil
        activityLog.record(ActivityEntry(event: "\(name)_start", op: operationID, trigger: trigger))
        let value = body()
        activityLog.record(ActivityEntry(event: "\(name)_end", op: operationID, trigger: trigger,
                                         result: outcome(value), reason: failureReason))
        (operationID, operationTrigger, failureReason) = outer
        return value
    }

    // One request actually attempted on the network (or one helper run).
    private func recordRequest(
        _ kind: String,
        result: String,
        http: Int? = nil,
        retry: Bool? = nil,
        reason: String? = nil
    ) {
        activityLog.record(ActivityEntry(event: "request", op: operationID, trigger: operationTrigger,
                                         kind: kind, retry: retry, result: result, http: http,
                                         reason: reason))
    }

    private func pollOutcome() -> String {
        if automaticPollSuspended { return "interrupted" }
        if failureReason != nil { return "failure" }
        return state.isSleeping ? "vehicle_sleeping" : "success"
    }

    private func loadInitialState() {
        let url = AppConfig.stateFileURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            state = PersistedState.initial()
            stateCorrupt = false
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode(PersistedState.self, from: data)
            state = decoded
            stateCorrupt = false
        } catch {
            state = PersistedState.initial()
            stateCorrupt = true
            state.lastError = "상태 파일 손상 (요청 차단됨)"
        }
    }

    private func persistState() -> Bool {
        guard !stateCorrupt else { return false }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(state)
            try PrivateFileStore.writeAtomicallyPrivate(data: data, to: AppConfig.stateFileURL)
            return true
        } catch {
            return false
        }
    }

    private func reserveRequestSlot() -> Result<Void, BudgetError> {
        if stateCorrupt {
            failureReason = "state_corrupt"
            return .failure(.corruptState)
        }

        let now = Date()
        let nowEpoch = now.timeIntervalSince1970
        let currentMonth = ISO8601Helper.utcMonthKey(for: now)

        // Never reset on clock rollback: only reset when UTC month advances AND clock >= highest seen.
        let clockRolledBack = (nowEpoch + 60 < state.ledger.highestTimestampUTC) || (currentMonth < state.ledger.highestMonthKeyUTC)
        if !clockRolledBack {
            if currentMonth > state.ledger.highestMonthKeyUTC {
                state.ledger.monthKeyUTC = currentMonth
                state.ledger.highestMonthKeyUTC = currentMonth
                state.ledger.count = 0
            }
            if nowEpoch > state.ledger.highestTimestampUTC {
                state.ledger.highestTimestampUTC = nowEpoch
            }
        }

        if state.ledger.count >= AppConfig.monthlySafeCap {
            failureReason = "budget_limit"
            return .failure(.limitReached)
        }

        state.ledger.count += 1
        guard persistState() else {
            state.ledger.count -= 1
            failureReason = "state_save_failed"
            return .failure(.persistFailed)
        }
        emitUIState()
        return .success(())
    }

    private func adaptivePollIntervalSeconds() -> TimeInterval {
        if state.isSleeping {
            return 60 * 60
        }
        if state.lastError != nil {
            return 30 * 60
        }
        if let snapshotData = state.reading?.snapshot,
           let root = try? JSONSerialization.jsonObject(with: snapshotData, options: []) as? [String: Any] {
            if let vehicle = root["vehicle_state"] as? [String: Any] {
                if let locked = vehicle["locked"] as? Bool, !locked {
                    return 5 * 60
                }
                let openKeys = ["df", "dr", "pf", "pr", "fd_window", "fp_window", "rd_window", "rp_window", "ft", "rt"]
                for key in openKeys {
                    if let val = vehicle[key] as? Int, val > 0 {
                        return 5 * 60
                    }
                }
            }
            if state.reading?.isCharging == true {
                return 10 * 60
            }
            if let climate = root["climate_state"] as? [String: Any],
               let isClimateOn = climate["is_climate_on"] as? Bool,
               isClimateOn {
                return 10 * 60
            }
        } else if state.reading?.isCharging == true {
            return 10 * 60
        }
        return 30 * 60
    }

    private func rationedInterval(now: Date) -> TimeInterval {
        let nowEpoch = now.timeIntervalSince1970
        let currentMonth = ISO8601Helper.utcMonthKey(for: now)
        let clockRolledBack = (nowEpoch + 60 < state.ledger.highestTimestampUTC) || (currentMonth < state.ledger.highestMonthKeyUTC)
        let effectiveCount = (!clockRolledBack && currentMonth > state.ledger.highestMonthKeyUTC) ? 0 : state.ledger.count
        let remainingRequests = AppConfig.monthlySafeCap - effectiveCount
        guard remainingRequests > 0 else { return .greatestFiniteMagnitude }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let comps = calendar.dateComponents([.year, .month], from: now)
        guard let startOfMonth = calendar.date(from: comps),
              let startOfNextMonth = calendar.date(byAdding: .month, value: 1, to: startOfMonth) else {
            return 0
        }
        let remainingMonthSeconds = max(0, startOfNextMonth.timeIntervalSince(now))
        return remainingMonthSeconds / Double(remainingRequests)
    }

    private func pollIfDue(trigger: String) {
        guard !isFetching else { return }
        if stateCorrupt {
            emitUIState()
            return
        }
        guard presence.isPresent else { return }

        // One-time upgrade migration: older persisted readings have no target SOC or no snapshot.
        // Allow that single poll to bypass only the interval guard; budgeting is untouched.
        let migrateMissingTarget = state.targetMigrationDone != true
            && state.reading != nil
            && state.reading?.chargeLimit == nil
        let migrateMissingSnapshot = state.snapshotMigrationDone != true
            && state.reading != nil
            && state.reading?.snapshot == nil
        if migrateMissingTarget {
            state.targetMigrationDone = true
            _ = persistState()
        }
        if migrateMissingSnapshot {
            state.snapshotMigrationDone = true
            _ = persistState()
        }

        let nowDate = Date()
        let now = nowDate.timeIntervalSince1970
        let effectiveInterval = max(adaptivePollIntervalSeconds(), rationedInterval(now: nowDate))
        if let lastAttempt = state.lastAttemptAt,
           (now - lastAttempt) < effectiveInterval,
           !migrateMissingTarget,
           !migrateMissingSnapshot {
            return
        }

        performAutomaticPoll(now: now, trigger: trigger)
    }

    private func hoverRefreshIfDue() {
        guard !isFetching else { return }
        if stateCorrupt {
            emitUIState()
            return
        }
        let absence = presence.absenceReason
        notePresence(absence)
        guard absence == nil else { return }

        let nowDate = Date()
        let now = nowDate.timeIntervalSince1970
        if let lastAttempt = state.lastAttemptAt {
            let elapsed = now - lastAttempt
            if state.isSleeping && elapsed < 60 * 60 {
                return
            }
            if state.lastError != nil && elapsed < 30 * 60 {
                return
            }
            let minHoverInterval = max(180.0, rationedInterval(now: nowDate))
            if elapsed < minHoverInterval {
                return
            }
        }

        performAutomaticPoll(now: now, trigger: "panel")
    }

    private func performAutomaticPoll(now: TimeInterval, trigger: String) {
        withOperation("poll", trigger: trigger,
                      outcome: { [unowned self] (_: Void) in self.pollOutcome() },
                      body: { self.runAutomaticPoll(now: now) })
        automaticPollSuspended = false
    }

    private func runAutomaticPoll(now: TimeInterval) {
        let previousAttempt = state.lastAttemptAt
        isFetching = true
        isAutomaticPoll = true
        automaticPollSuspended = false
        defer {
            isFetching = false
            isAutomaticPoll = false
            emitUIState()
        }

        state.lastAttemptAt = now
        if !persistState() {
            state.lastError = "상태 저장 실패 (요청 차단됨)"
            failureReason = "state_save_failed"
            return
        }

        performPoll()

        // Interrupted by absence: keep the poll due so it runs once on return.
        if automaticPollSuspended {
            state.lastAttemptAt = previousAttempt
            failureReason = pauseReason?.hasPrefix("network_") == true ? pauseReason : "user_absent"
            _ = persistState()
        }
    }

    // Checked before every new request. User commands and their follow-up are never gated.
    private func suspendAutomaticRequestIfAbsent() -> Bool {
        guard isAutomaticPoll, let reason = presence.absenceReason else { return false }
        notePresence(reason)
        automaticPollSuspended = true
        return true
    }

    private func loadClientCredentials() -> ClientCredentials? {
        guard let data = try? Data(contentsOf: AppConfig.clientFileURL) else { return nil }
        return try? JSONDecoder().decode(ClientCredentials.self, from: data)
    }

    private func loadTokens() -> OAuthTokens? {
        guard let data = try? Data(contentsOf: AppConfig.tokensFileURL) else { return nil }
        return try? JSONDecoder().decode(OAuthTokens.self, from: data)
    }

    private func saveTokens(_ tokens: OAuthTokens) -> Bool {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(tokens)
            try PrivateFileStore.writeAtomicallyPrivate(data: data, to: AppConfig.tokensFileURL)
            return true
        } catch {
            return false
        }
    }

    private func formURLEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private func refreshTokens(
        client: ClientCredentials,
        current: OAuthTokens,
        after401: Bool = false
    ) -> RequestResult<OAuthTokens> {
        if suspendAutomaticRequestIfAbsent() {
            return .failure("자동 조회 중단")
        }
        switch reserveRequestSlot() {
        case .failure(.corruptState):
            return .failure("상태 파일 손상 (요청 차단됨)")
        case .failure(.limitReached):
            return .failure("월간 요청 안전 한도 도달")
        case .failure(.persistFailed):
            return .failure("상태 저장 실패 (요청 차단됨)")
        case .success:
            break
        }

        var request = URLRequest(url: AppConfig.tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let bodyString = [
            "grant_type=refresh_token",
            "client_id=\(formURLEncode(client.client_id))",
            "refresh_token=\(formURLEncode(current.refresh_token))"
        ].joined(separator: "&")
        request.httpBody = bodyString.data(using: .utf8)

        let why = after401 ? "after_401" : "expiring"
        func record(_ result: String, http: Int? = nil) {
            if result != "success" {
                failureReason = "token_refresh_\(result)"
            }
            recordRequest("token_refresh", result: result, http: http, retry: false, reason: why)
        }

        switch httpClient.performSync(request) {
        case .failure(let error):
            record(error.code)
            return .failure("토큰 갱신 네트워크 오류")
        case .success(let (data, response)):
            guard response.statusCode == 200 else {
                record("http_error", http: response.statusCode)
                return .failure("토큰 갱신 실패 (HTTP \(response.statusCode))")
            }
            guard let decoded = try? JSONDecoder().decode(TokenRefreshResponse.self, from: data),
                  !decoded.access_token.isEmpty else {
                record("parse_failed", http: 200)
                return .failure("토큰 응답 해석 실패")
            }
            let nextRefresh = (decoded.refresh_token?.isEmpty == false) ? decoded.refresh_token! : current.refresh_token
            let nextExpires = decoded.expires_in ?? current.expires_in
            let rotated = OAuthTokens(
                access_token: decoded.access_token,
                refresh_token: nextRefresh,
                obtained_at: ISO8601Helper.formatWithFractionalSeconds(Date()),
                expires_in: nextExpires
            )
            guard saveTokens(rotated) else {
                record("save_failed", http: 200)
                return .failure("토큰 저장 실패")
            }
            record("success", http: 200)
            return .success(rotated)
        }
    }

    private func authorizedGET(
        url: URL,
        kind: String,
        client: ClientCredentials,
        tokens: inout OAuthTokens
    ) -> RequestResult<(Data, HTTPURLResponse)> {
        if tokens.isNearingExpiry() {
            switch refreshTokens(client: client, current: tokens) {
            case .success(let updated):
                tokens = updated
            case .failure(let msg):
                return .failure(msg)
            }
        }

        for attempt in 0..<2 {
            if suspendAutomaticRequestIfAbsent() {
                return .failure("자동 조회 중단")
            }
            switch reserveRequestSlot() {
            case .failure(.corruptState):
                return .failure("상태 파일 손상 (요청 차단됨)")
            case .failure(.limitReached):
                return .failure("월간 요청 안전 한도 도달")
            case .failure(.persistFailed):
                return .failure("상태 저장 실패 (요청 차단됨)")
            case .success:
                break
            }

            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("Bearer \(tokens.access_token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            switch httpClient.performSync(request) {
            case .failure(let error):
                failureReason = error.code
                recordRequest(kind, result: error.code, retry: attempt > 0)
                return .failure("네트워크 연결 오류")
            case .success(let (data, response)):
                let status = response.statusCode
                let result = status == 200 ? "http_ok"
                    : (status == 408 && kind != "vehicle_list" ? "vehicle_sleeping" : "http_error")
                recordRequest(kind, result: result, http: status, retry: attempt > 0)
                if response.statusCode == 401 && attempt == 0 {
                    switch refreshTokens(client: client, current: tokens, after401: true) {
                    case .success(let updated):
                        tokens = updated
                        continue
                    case .failure(let msg):
                        return .failure(msg)
                    }
                }
                return .success((data, response))
            }
        }

        return .failure("인증 실패 (HTTP 401)")
    }

    private static let chargeStateAllowedKeys: Set<String> = [
        "battery_level", "charging_state", "timestamp", "charge_limit_soc",
        "battery_range", "charge_energy_added", "charge_miles_added_rated",
        "charge_rate", "minutes_to_full_charge", "charger_power",
        "charger_voltage", "charger_actual_current", "charge_port_door_open",
        "charge_port_latch"
    ]

    private static let vehicleStateAllowedKeys: Set<String> = [
        "timestamp", "df", "dr", "pf", "pr",
        "fd_window", "fp_window", "rd_window", "rp_window",
        "ft", "rt", "locked"
    ]

    private static let climateStateAllowedKeys: Set<String> = [
        "timestamp", "inside_temp", "outside_temp", "is_climate_on",
        "driver_temp_setting", "passenger_temp_setting",
        "seat_heater_left", "seat_heater_right",
        "seat_heater_rear_left", "seat_heater_rear_right",
        "seat_heater_third_row_left", "seat_heater_third_row_right",
        "steering_wheel_heater", "steering_wheel_heat_level",
        "auto_seat_climate_left", "auto_seat_climate_right",
        "seat_fan_front_left", "seat_fan_front_right",
        "seat_fan_second_row_left", "seat_fan_second_row_right",
        "fan_status"
    ]

    private func buildFilteredSnapshot(from data: Data) -> Data? {
        guard let root = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: Any],
              let response = root["response"] as? [String: Any] else {
            return nil
        }
        var filteredResponse: [String: Any] = [:]
        let sections: [(String, Set<String>)] = [
            ("charge_state", Self.chargeStateAllowedKeys),
            ("vehicle_state", Self.vehicleStateAllowedKeys),
            ("climate_state", Self.climateStateAllowedKeys)
        ]
        for (sectionName, allowedKeys) in sections {
            if let sectionDict = response[sectionName] as? [String: Any] {
                var filteredSection: [String: Any] = [:]
                for key in allowedKeys {
                    if let value = sectionDict[key] {
                        filteredSection[key] = value
                    }
                }
                if !filteredSection.isEmpty {
                    filteredResponse[sectionName] = filteredSection
                }
            }
        }
        guard !filteredResponse.isEmpty else { return nil }
        return try? JSONSerialization.data(withJSONObject: filteredResponse, options: [.sortedKeys])
    }

    private func extractChargeEnergyAdded(from snapshotData: Data?) -> Double? {
        guard let snapshotData = snapshotData,
              let root = try? JSONSerialization.jsonObject(with: snapshotData, options: []) as? [String: Any],
              let charge = root["charge_state"] as? [String: Any] else {
            return nil
        }
        if let d = charge["charge_energy_added"] as? Double {
            return d
        }
        if let i = charge["charge_energy_added"] as? Int {
            return Double(i)
        }
        return nil
    }

    private func computeSessionStart(
        previous: BatteryReading?,
        newChargingState: String,
        newTimestampMs: Int64,
        newSnapshot: Data?
    ) -> Date? {
        guard newChargingState == "Charging" else {
            return nil
        }
        guard let prev = previous else {
            return nil
        }
        if prev.isCharging {
            if let prevEnergy = extractChargeEnergyAdded(from: prev.snapshot),
               let currEnergy = extractChargeEnergyAdded(from: newSnapshot),
               currEnergy < prevEnergy {
                return Date(timeIntervalSince1970: TimeInterval(newTimestampMs) / 1000.0)
            }
            return prev.sessionStart
        } else {
            let isRecent = (newTimestampMs - prev.timestampMs) <= 2 * 3600 * 1000
            if isRecent {
                return Date(timeIntervalSince1970: TimeInterval(newTimestampMs) / 1000.0)
            }
            return nil
        }
    }

    private func performPoll() {
        guard let client = loadClientCredentials() else {
            recordFailure("클라이언트 설정 없음", reason: "client_config_missing")
            return
        }
        guard var tokens = loadTokens() else {
            recordFailure("인증 토큰 없음", reason: "token_missing")
            return
        }

        // Discover VIN once and persist privately.
        if state.vin == nil || state.vin?.isEmpty == true {
            guard let vehiclesURL = URL(string: "\(AppConfig.fleetBaseURL)/api/1/vehicles") else {
                recordFailure("잘못된 API 주소", reason: "invalid_address")
                return
            }
            switch authorizedGET(url: vehiclesURL, kind: "vehicle_list", client: client, tokens: &tokens) {
            case .failure(let msg):
                recordFailure(msg)
                return
            case .success(let (data, response)):
                guard response.statusCode == 200 else {
                    recordFailure("차량 목록 조회 실패 (HTTP \(response.statusCode))", reason: "http_\(response.statusCode)")
                    return
                }
                guard let decoded = try? JSONDecoder().decode(VehiclesResponse.self, from: data),
                      let vin = decoded.response.first?.vin,
                      !vin.isEmpty else {
                    recordFailure("접근 가능한 차량 없음", reason: "parse_failed_or_no_vehicle")
                    return
                }
                state.vin = vin
                _ = persistState()
            }
        }

        guard let vin = state.vin, !vin.isEmpty else {
            recordFailure("접근 가능한 차량 없음", reason: "vehicle_missing")
            return
        }

        guard let encodedVIN = vin.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let dataURL = URL(string: "\(AppConfig.fleetBaseURL)/api/1/vehicles/\(encodedVIN)/vehicle_data?endpoints=charge_state%3Bvehicle_state%3Bclimate_state") else {
            recordFailure("잘못된 차량 주소", reason: "invalid_address")
            return
        }

        switch authorizedGET(url: dataURL, kind: "vehicle_data", client: client, tokens: &tokens) {
        case .failure(let msg):
            recordFailure(msg)
            return
        case .success(let (data, response)):
            if response.statusCode == 408 {
                state.isSleeping = true
                state.isStale = true
                state.lastError = nil
                _ = persistState()
                return
            }
            guard response.statusCode == 200 else {
                recordFailure("차량 데이터 조회 실패 (HTTP \(response.statusCode))", reason: "http_\(response.statusCode)")
                return
            }
            guard let decoded = try? JSONDecoder().decode(VehicleDataResponse.self, from: data),
                  let charge = decoded.response?.charge_state,
                  let level = charge.battery_level else {
                recordFailure("배터리 정보 해석 실패", reason: "parse_failed")
                return
            }

            let clampedLevel = max(0, min(100, level))
            let chargingState = charge.charging_state ?? "Unknown"
            let timestampMs = charge.timestamp ?? Int64(Date().timeIntervalSince1970 * 1000.0)
            let snapshotData = buildFilteredSnapshot(from: data)
            let sessionStart = computeSessionStart(
                previous: state.reading,
                newChargingState: chargingState,
                newTimestampMs: timestampMs,
                newSnapshot: snapshotData
            )

            state.reading = BatteryReading(
                batteryLevel: clampedLevel,
                chargingState: chargingState,
                timestampMs: timestampMs,
                chargeLimit: charge.charge_limit_soc,
                snapshot: snapshotData,
                sessionStart: sessionStart
            )
            state.isStale = false
            state.isSleeping = false
            state.lastError = nil
            _ = persistState()
        }
    }

    private func recordFailure(_ message: String, reason: String? = nil) {
        // Stopping for absence is not an error; keep the previous state and backoff.
        guard !automaticPollSuspended else { return }
        failureReason = reason ?? failureReason ?? "unclassified"
        state.isSleeping = false
        if state.reading != nil {
            state.isStale = true
        }
        state.lastError = message
        _ = persistState()
    }

    private func emitUIState() {
        let snapshot = UIState(
            reading: state.reading,
            isStale: state.isStale,
            isSleeping: state.isSleeping,
            lastError: state.lastError,
            monthlyCount: state.ledger.count,
            stateCorrupt: stateCorrupt
        )
        DispatchQueue.main.async { [onUIUpdate] in
            onUIUpdate(snapshot)
        }
    }
}

// MARK: - Custom 20pt Menu Bar Icon

private enum StatusIconRenderer {
    private static let teslaRed = NSColor(srgbRed: 0xE8 / 255.0, green: 0x21 / 255.0, blue: 0x27 / 255.0, alpha: 1.0)
    private static let teslaYellow = NSColor(srgbRed: 0xFF / 255.0, green: 0xDF / 255.0, blue: 0x22 / 255.0, alpha: 1.0)

    static func breathingColor(phase: Double) -> NSColor {
        let wrapped = phase.truncatingRemainder(dividingBy: 1.0)
        let mix = (1.0 - cos(2.0 * .pi * wrapped)) / 2.0
        return NSColor(
            srgbRed: teslaYellow.redComponent + (teslaRed.redComponent - teslaYellow.redComponent) * mix,
            green: teslaYellow.greenComponent + (teslaRed.greenComponent - teslaYellow.greenComponent) * mix,
            blue: teslaYellow.blueComponent + (teslaRed.blueComponent - teslaYellow.blueComponent) * mix,
            alpha: 1.0
        )
    }

    static func makeIcon(batteryLevel: Int?, targetChargeLimit: Int?, isStale: Bool, colorPhase: Double?) -> NSImage {
        let tColor = colorPhase.map { StatusIconRenderer.breathingColor(phase: $0) } ?? StatusIconRenderer.teslaRed
        let size = NSSize(width: 20, height: 20)
        let image = NSImage(size: size, flipped: false) { rect in
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let radius: CGFloat = 8.2
            let lineWidth: CGFloat = 1.9

            // Background gray track
            let trackPath = NSBezierPath()
            trackPath.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360, clockwise: false)
            trackPath.lineWidth = lineWidth
            NSColor.labelColor.withAlphaComponent(0.22).setStroke()
            trackPath.stroke()

            // Proportional rounded battery arc clockwise from top (90 deg)
            if let level = batteryLevel {
                let fraction = CGFloat(max(0, min(100, level))) / 100.0
                if fraction > 0 {
                    let startAngle: CGFloat = 90.0
                    let endAngle: CGFloat = 90.0 - (360.0 * fraction)
                    let arcPath = NSBezierPath()
                    arcPath.appendArc(
                        withCenter: center,
                        radius: radius,
                        startAngle: startAngle,
                        endAngle: endAngle,
                        clockwise: true
                    )
                    arcPath.lineWidth = lineWidth
                    arcPath.lineCapStyle = .round

                    let baseColor: NSColor
                    if level < 20 {
                        baseColor = NSColor.systemRed
                    } else if level < 40 {
                        baseColor = NSColor.systemOrange
                    } else {
                        baseColor = NSColor.systemGreen
                    }
                    (isStale ? baseColor.withAlphaComponent(0.65) : baseColor).setStroke()
                    arcPath.stroke()
                }
            }

            // Optional target-SOC marker: one thin radial tick outside the logo.
            if let target = targetChargeLimit, (1...100).contains(target) {
                let angle = CGFloat.pi / 2.0 - 2.0 * CGFloat.pi * CGFloat(target) / 100.0
                let innerPoint = NSPoint(
                    x: center.x + cos(angle) * 6.2,
                    y: center.y + sin(angle) * 6.2
                )
                let outerPoint = NSPoint(
                    x: center.x + cos(angle) * 10.6,
                    y: center.y + sin(angle) * 10.6
                )
                let outlinePath = NSBezierPath()
                outlinePath.move(to: innerPoint)
                outlinePath.line(to: outerPoint)
                outlinePath.lineWidth = 3.0
                outlinePath.lineCapStyle = .round
                NSColor.black.withAlphaComponent(0.35).setStroke()
                outlinePath.stroke()

                let tickPath = NSBezierPath()
                tickPath.move(to: innerPoint)
                tickPath.line(to: outerPoint)
                tickPath.lineWidth = 2.0
                tickPath.lineCapStyle = .round
                tColor.setStroke()
                tickPath.stroke()
            }

            // Center Tesla "T" shape (cap, curved shoulders, tapered stem)
            tColor.setFill()

            NSGraphicsContext.saveGraphicsState()
            let shift = NSAffineTransform()
            shift.translateX(by: 0, yBy: -1)
            shift.concat()

            // Upper curved cap
            let cap = NSBezierPath()
            cap.move(to: NSPoint(x: 5.5, y: 13.7))
            cap.curve(
                to: NSPoint(x: 14.5, y: 13.7),
                controlPoint1: NSPoint(x: 8.2, y: 14.7),
                controlPoint2: NSPoint(x: 11.8, y: 14.7)
            )
            cap.line(to: NSPoint(x: 14.1, y: 13.0))
            cap.curve(
                to: NSPoint(x: 5.9, y: 13.0),
                controlPoint1: NSPoint(x: 11.7, y: 13.85),
                controlPoint2: NSPoint(x: 8.3, y: 13.85)
            )
            cap.close()
            cap.fill()

            // Main T with curved shoulders and tapered stem
            let tPath = NSBezierPath()
            tPath.move(to: NSPoint(x: 5.8, y: 12.2))
            tPath.curve(
                to: NSPoint(x: 8.9, y: 12.75),
                controlPoint1: NSPoint(x: 7.0, y: 12.6),
                controlPoint2: NSPoint(x: 8.0, y: 12.75)
            )
            tPath.line(to: NSPoint(x: 10.0, y: 11.85))
            tPath.line(to: NSPoint(x: 11.1, y: 12.75))
            tPath.curve(
                to: NSPoint(x: 14.2, y: 12.2),
                controlPoint1: NSPoint(x: 12.0, y: 12.75),
                controlPoint2: NSPoint(x: 13.0, y: 12.6)
            )
            tPath.line(to: NSPoint(x: 13.4, y: 11.35))
            tPath.curve(
                to: NSPoint(x: 11.05, y: 11.65),
                controlPoint1: NSPoint(x: 12.5, y: 11.65),
                controlPoint2: NSPoint(x: 11.7, y: 11.7)
            )
            tPath.line(to: NSPoint(x: 10.0, y: 5.2))
            tPath.line(to: NSPoint(x: 8.95, y: 11.65))
            tPath.curve(
                to: NSPoint(x: 6.6, y: 11.35),
                controlPoint1: NSPoint(x: 8.3, y: 11.7),
                controlPoint2: NSPoint(x: 7.5, y: 11.65)
            )
            tPath.close()
            tPath.fill()

            NSGraphicsContext.restoreGraphicsState()

            return true
        }
        image.isTemplate = false
        return image
    }
}

// MARK: - AppDelegate

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let singletonLock = SingletonLock()
    private let dashboard = HoverDashboard()
    private var statusItem: NSStatusItem!
    private var controller: TeslaMonitorController!
    private var latestUIState: UIState?
    private var breathingTimer: Timer?
    private var breathingStartDate: Date?
    private let breathingPeriodSeconds: TimeInterval = 4.0
    private var commandInFlight = false
    private var seatCommandInFlight = false
    private var commandBlockedUntil: TimeInterval = 0
    private var loginItemMenuItem: NSMenuItem?

    private lazy var contextMenu: NSMenu = {
        let menu = NSMenu()
        let loginItem = NSMenuItem(
            title: "로그인 시 자동 실행",
            action: #selector(toggleLoginItem),
            keyEquivalent: ""
        )
        loginItem.target = self
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(loginItem)
        loginItemMenuItem = loginItem

        let quitItem = NSMenuItem(title: "종료", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        menu.delegate = self
        return menu
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard singletonLock.acquire() else {
            NSApp.terminate(nil)
            return
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(handleStatusButtonAction(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            dashboard.attach(to: button) { [weak self] in
                MainActor.assumeIsolated {
                    self?.controller?.requestHoverRefresh()
                }
            }
            dashboard.onCommand = { [weak self] action in
                MainActor.assumeIsolated {
                    self?.handleUserCommand(action)
                }
            }
        }
        applyUIState(UIState(
            reading: nil,
            isStale: false,
            isSleeping: false,
            lastError: nil,
            monthlyCount: 0,
            stateCorrupt: false
        ))

        controller = TeslaMonitorController { [weak self] uiState in
            MainActor.assumeIsolated {
                self?.applyUIState(uiState)
            }
        }
        controller.start()
        handleLoginItemRegistrationIfNeeded()
    }

    private func handleUserCommand(_ action: String) {
        // Seat clicks are debounced by the dashboard, so they skip the time lockout only.
        let isSeat = ClimateCommand.isSeatAction(action)
        let isChargeLimit = ClimateCommand.isChargeLimitAction(action)
        guard let controller = controller,
              !commandInFlight,
              isSeat || ProcessInfo.processInfo.systemUptime >= commandBlockedUntil else {
            // Release a dropped seat request unless another seat request is still running.
            if isSeat && !seatCommandInFlight {
                dashboard.seatCommandFinished(success: false)
            } else if isChargeLimit {
                dashboard.chargeLimitCommandFinished(success: false)
            }
            return
        }
        commandInFlight = true
        seatCommandInFlight = isSeat
        dashboard.commandStatus("차량에 명령을 보내는 중입니다…", busy: true)
        controller.performCommand(action) { [weak self] message, success in
            MainActor.assumeIsolated {
                guard let self = self else { return }
                self.commandInFlight = false
                self.seatCommandInFlight = false
                self.commandBlockedUntil = ProcessInfo.processInfo.systemUptime + ClimateCommand.debounceSeconds
                if isSeat {
                    self.dashboard.seatCommandFinished(success: success)
                }
                if isChargeLimit {
                    self.dashboard.chargeLimitCommandFinished(success: success)
                }
                self.dashboard.commandStatus(message, busy: false)
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NotificationCenter.default.post(name: Notification.Name("TMBPreview"), object: nil)
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        refreshLoginItemMenuItem()
    }

    func menuWillOpen(_ menu: NSMenu) {
        refreshLoginItemMenuItem()
    }

    // Register once ever on first launch; later user or system changes stay authoritative across upgrades.
    private func handleLoginItemRegistrationIfNeeded() {
        let service = SMAppService.mainApp
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: AppConfig.loginItemAutoRegistrationAttemptedKey) else {
            return
        }

        switch service.status {
        case .enabled:
            defaults.set(true, forKey: AppConfig.loginItemAutoRegistrationAttemptedKey)
        case .requiresApproval:
            defaults.set(true, forKey: AppConfig.loginItemAutoRegistrationAttemptedKey)
            presentLoginItemApprovalPrompt()
        case .notRegistered, .notFound:
            do {
                try service.register()
            } catch {
                presentLoginItemError("로그인 시 자동 실행을 켤 수 없습니다.\n\(error.localizedDescription)")
                return
            }
            defaults.set(true, forKey: AppConfig.loginItemAutoRegistrationAttemptedKey)
            if SMAppService.mainApp.status == .requiresApproval {
                presentLoginItemApprovalPrompt()
            }
        @unknown default:
            break
        }
    }

    @objc private func handleStatusButtonAction(_ sender: NSStatusBarButton) {
        if let event = NSApp.currentEvent,
           event.type == .rightMouseUp || (event.type == .leftMouseUp && event.modifierFlags.contains(.control)) {
            dashboard.dismiss()
            contextMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height), in: sender)
            return
        }
        dashboard.toggle()
    }

    @objc private func toggleLoginItem() {
        let service = SMAppService.mainApp
        switch service.status {
        case .enabled:
            do {
                try service.unregister()
            } catch {
                presentLoginItemError("로그인 시 자동 실행을 끌 수 없습니다.\n\(error.localizedDescription)")
                return
            }
        case .notRegistered, .notFound:
            do {
                try service.register()
            } catch {
                presentLoginItemError("로그인 시 자동 실행을 켤 수 없습니다.\n\(error.localizedDescription)")
                return
            }
            if SMAppService.mainApp.status == .requiresApproval {
                presentLoginItemApprovalPrompt()
            }
        case .requiresApproval:
            presentLoginItemApprovalPrompt()
            return
        @unknown default:
            presentLoginItemError("현재 앱 구성에서는 로그인 항목을 사용할 수 없습니다.")
            return
        }
        refreshLoginItemMenuItem()
    }

    private func presentLoginItemApprovalPrompt() {
        let alert = NSAlert()
        alert.messageText = "로그인 시 자동 실행"
        alert.informativeText = "시스템 설정의 로그인 항목에서 TMB를 허용하면 앱이 다시 로그인할 때 자동으로 실행됩니다."
        alert.alertStyle = .informational
        alert.addButton(withTitle: "시스템 설정 열기")
        alert.addButton(withTitle: "나중에")
        if alert.runModal() == .alertFirstButtonReturn {
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    private func presentLoginItemError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "로그인 시 자동 실행"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "확인")
        alert.runModal()
    }

    private func refreshLoginItemMenuItem() {
        guard let menuItem = loginItemMenuItem else { return }
        menuItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    private func chargeLimitLabel(_ target: Int?) -> String? {
        guard let target = target, (1...100).contains(target) else { return nil }
        return "\(target)%"
    }

    private func chargingStateKorean(_ raw: String) -> String {
        switch raw {
        case "Charging": return "충전 중"
        case "Complete": return "충전 완료"
        case "Stopped": return "충전 중지"
        case "Disconnected": return "충전기 미연결"
        case "NoPower": return "전원 없음"
        case "Starting": return "충전 시작 중"
        default: return raw
        }
    }

    private func breathingIsActive(_ ui: UIState) -> Bool {
        guard let reading = ui.reading, reading.isCharging, !ui.isStale else { return false }
        return !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func breathPhase(at date: Date) -> Double {
        guard let start = breathingStartDate else { return 0 }
        return date.timeIntervalSince(start) / breathingPeriodSeconds
    }

    private func startBreathingTimer() {
        guard breathingTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateBreathingFrame() }
        }
        RunLoop.main.add(timer, forMode: .common)
        breathingTimer = timer
    }

    private func stopBreathingTimer() {
        guard let timer = breathingTimer else { return }
        timer.invalidate()
        breathingTimer = nil
    }

    private func updateBreathingFrame() {
        guard let ui = latestUIState,
              let reading = ui.reading,
              let button = statusItem.button,
              reading.isCharging,
              !ui.isStale,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        button.image = StatusIconRenderer.makeIcon(
            batteryLevel: reading.batteryLevel,
            targetChargeLimit: reading.chargeLimit,
            isStale: ui.isStale,
            colorPhase: breathPhase(at: Date())
        )
    }

    private func applyUIState(_ ui: UIState) {
        latestUIState = ui
        let reading = ui.reading
        let charging = reading?.isCharging ?? false
        let reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let breathing = breathingIsActive(ui)

        if breathing {
            if breathingStartDate == nil {
                breathingStartDate = Date()
            }
            startBreathingTimer()
        } else {
            breathingStartDate = nil
            stopBreathingTimer()
        }

        let colorPhase: Double?
        if breathing {
            colorPhase = breathPhase(at: Date())
        } else if charging && !ui.isStale && reducedMotion {
            colorPhase = 0.0
        } else {
            colorPhase = nil
        }

        if let button = statusItem.button {
            button.image = StatusIconRenderer.makeIcon(
                batteryLevel: reading?.batteryLevel,
                targetChargeLimit: reading?.chargeLimit,
                isStale: ui.isStale,
                colorPhase: colorPhase
            )
            button.imagePosition = .imageOnly
            button.title = ""

            let accessibleText: String
            if let reading = ui.reading {
                let stateLabel = chargingStateKorean(reading.chargingState)
                let staleSuffix = ui.isStale ? ", 이전 측정값" : ""
                let targetLabel = chargeLimitLabel(reading.chargeLimit)
                let targetSuffix = targetLabel.map { ", 목표 \($0)" } ?? ""
                accessibleText = "\(AppConfig.shortName) 배터리 \(reading.batteryLevel)%, \(stateLabel)\(staleSuffix)\(targetSuffix)"
            } else {
                accessibleText = "\(AppConfig.shortName) 배터리 정보 없음"
            }

            button.setAccessibilityTitle(accessibleText)
        }

        dashboard.update(
            data: ui.reading?.snapshot,
            measured: ui.reading?.measurementDate,
            stale: ui.isStale || ui.isSleeping || ui.lastError != nil,
            message: ui.lastError,
            started: ui.reading?.sessionStart,
            count: ui.monthlyCount
        )
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

// MARK: - Entrypoint

let app = NSApplication.shared
private let appDelegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = appDelegate
app.setActivationPolicy(.accessory)
app.run()
