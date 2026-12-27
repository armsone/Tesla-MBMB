import Cocoa

// MARK: - Data Model

private struct DashboardSnapshot {
    // Charge state
    var batteryLevel: Int?
    var chargingState: String?
    var chargeTimestamp: Double?
    var chargeLimitSOC: Int?
    var batteryRangeMiles: Double?
    var chargeEnergyAdded: Double?
    var chargeMilesAddedRated: Double?
    var chargeRateMilesPerHour: Double?
    var minutesToFullCharge: Int?
    var chargerPower: Int?
    var chargerVoltage: Int?
    var chargerActualCurrent: Int?
    var chargePortDoorOpen: Bool?
    var chargePortLatch: String?

    // Vehicle state
    var vehicleTimestamp: Double?
    var df: Int?
    var dr: Int?
    var pf: Int?
    var pr: Int?
    var fdWindow: Int?
    var fpWindow: Int?
    var rdWindow: Int?
    var rpWindow: Int?
    var ft: Int?
    var rt: Int?
    var locked: Bool?

    // Climate state
    var climateTimestamp: Double?
    var insideTemp: Double?
    var outsideTemp: Double?
    var isClimateOn: Bool?
    var fanStatus: Int?
    var driverTempSetting: Double?
    var passengerTempSetting: Double?
    var seatHeaterLeft: Int?
    var seatHeaterRight: Int?
    var seatHeaterRearLeft: Int?
    var seatHeaterRearRight: Int?
    var seatHeaterThirdRowLeft: Int?
    var seatHeaterThirdRowRight: Int?
    var steeringWheelHeater: Bool?
    var steeringWheelHeatLevel: Int?
    var autoSeatClimateLeft: Bool?
    var autoSeatClimateRight: Bool?
    var seatFanFrontLeft: Int?
    var seatFanFrontRight: Int?
    var seatFanSecondRowLeft: Int?
    var seatFanSecondRowRight: Int?

    // Metadata
    var measured: Date?
    var stale: Bool = false
    var message: String?
    var started: Date?
    var count: Int = 0
    var hasData: Bool = false

    var isCharging: Bool {
        guard let state = chargingState?.lowercased() else { return false }
        return state == "charging" || state == "starting"
    }

    var isBreezeActive: Bool {
        return (isClimateOn == true) && ((fanStatus ?? 0) > 0)
    }

    var effectiveMeasuredDate: Date? {
        if let measured = measured { return measured }
        let candidates = [chargeTimestamp, vehicleTimestamp, climateTimestamp].compactMap { $0 }
        guard let latest = candidates.max(), latest > 0 else { return nil }
        let seconds = latest > 1_000_000_000_000 ? latest / 1000.0 : latest
        return Date(timeIntervalSince1970: seconds)
    }

    static func parse(
        data: Data?,
        measured: Date?,
        stale: Bool,
        message: String?,
        started: Date?,
        count: Int
    ) -> DashboardSnapshot {
        var snap = DashboardSnapshot()
        snap.measured = measured
        snap.stale = stale
        snap.message = message
        snap.started = started
        snap.count = count

        guard let data = data,
              let json = try? JSONSerialization.jsonObject(with: data, options: []),
              let topDict = json as? [String: Any] else {
            return snap
        }

        let root = (topDict["response"] as? [String: Any]) ?? topDict
        let charge = root["charge_state"] as? [String: Any]
        let vehicle = root["vehicle_state"] as? [String: Any]
        let climate = root["climate_state"] as? [String: Any]

        if charge != nil || vehicle != nil || climate != nil {
            snap.hasData = true
        }

        // charge_state
        snap.batteryLevel = intValue(charge, "battery_level")
        snap.chargingState = stringValue(charge, "charging_state")
        snap.chargeTimestamp = doubleValue(charge, "timestamp")
        snap.chargeLimitSOC = intValue(charge, "charge_limit_soc")
        snap.batteryRangeMiles = doubleValue(charge, "battery_range")
        snap.chargeEnergyAdded = doubleValue(charge, "charge_energy_added")
        snap.chargeMilesAddedRated = doubleValue(charge, "charge_miles_added_rated")
        snap.chargeRateMilesPerHour = doubleValue(charge, "charge_rate")
        snap.minutesToFullCharge = intValue(charge, "minutes_to_full_charge")
        snap.chargerPower = intValue(charge, "charger_power")
        snap.chargerVoltage = intValue(charge, "charger_voltage")
        snap.chargerActualCurrent = intValue(charge, "charger_actual_current")
        snap.chargePortDoorOpen = boolValue(charge, "charge_port_door_open")
        snap.chargePortLatch = stringValue(charge, "charge_port_latch")

        // vehicle_state
        snap.vehicleTimestamp = doubleValue(vehicle, "timestamp")
        snap.df = intValue(vehicle, "df")
        snap.dr = intValue(vehicle, "dr")
        snap.pf = intValue(vehicle, "pf")
        snap.pr = intValue(vehicle, "pr")
        snap.fdWindow = intValue(vehicle, "fd_window")
        snap.fpWindow = intValue(vehicle, "fp_window")
        snap.rdWindow = intValue(vehicle, "rd_window")
        snap.rpWindow = intValue(vehicle, "rp_window")
        snap.ft = intValue(vehicle, "ft")
        snap.rt = intValue(vehicle, "rt")
        snap.locked = boolValue(vehicle, "locked")

        // climate_state
        snap.climateTimestamp = doubleValue(climate, "timestamp")
        snap.insideTemp = doubleValue(climate, "inside_temp")
        snap.outsideTemp = doubleValue(climate, "outside_temp")
        snap.isClimateOn = boolValue(climate, "is_climate_on")
        snap.fanStatus = intValue(climate, "fan_status")
        snap.driverTempSetting = doubleValue(climate, "driver_temp_setting")
        snap.passengerTempSetting = doubleValue(climate, "passenger_temp_setting")
        snap.seatHeaterLeft = intValue(climate, "seat_heater_left")
        snap.seatHeaterRight = intValue(climate, "seat_heater_right")
        snap.seatHeaterRearLeft = intValue(climate, "seat_heater_rear_left")
        snap.seatHeaterRearRight = intValue(climate, "seat_heater_rear_right")
        snap.seatHeaterThirdRowLeft = intValue(climate, "seat_heater_third_row_left")
        snap.seatHeaterThirdRowRight = intValue(climate, "seat_heater_third_row_right")
        snap.steeringWheelHeater = boolValue(climate, "steering_wheel_heater")
        snap.steeringWheelHeatLevel = intValue(climate, "steering_wheel_heat_level")
        snap.autoSeatClimateLeft = boolValue(climate, "auto_seat_climate_left")
        snap.autoSeatClimateRight = boolValue(climate, "auto_seat_climate_right")
        snap.seatFanFrontLeft = intValue(climate, "seat_fan_front_left")
        snap.seatFanFrontRight = intValue(climate, "seat_fan_front_right")
        snap.seatFanSecondRowLeft = intValue(climate, "seat_fan_second_row_left")
        snap.seatFanSecondRowRight = intValue(climate, "seat_fan_second_row_right")

        return snap
    }

    private static func intValue(_ dict: [String: Any]?, _ key: String) -> Int? {
        guard let raw = dict?[key], !(raw is NSNull) else { return nil }
        if let n = raw as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() {
                return n.boolValue ? 1 : 0
            }
            return n.intValue
        }
        if let s = raw as? String, let i = Int(s) {
            return i
        }
        return nil
    }

    private static func doubleValue(_ dict: [String: Any]?, _ key: String) -> Double? {
        guard let raw = dict?[key], !(raw is NSNull) else { return nil }
        if let n = raw as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return nil }
            return n.doubleValue
        }
        if let s = raw as? String, let d = Double(s) {
            return d
        }
        return nil
    }

    private static func boolValue(_ dict: [String: Any]?, _ key: String) -> Bool? {
        guard let raw = dict?[key], !(raw is NSNull) else { return nil }
        if let b = raw as? Bool { return b }
        if let n = raw as? NSNumber { return n.boolValue }
        if let s = raw as? String {
            let lower = s.lowercased()
            if lower == "true" || lower == "1" { return true }
            if lower == "false" || lower == "0" { return false }
        }
        return nil
    }

    private static func stringValue(_ dict: [String: Any]?, _ key: String) -> String? {
        guard let raw = dict?[key], !(raw is NSNull) else { return nil }
        if let s = raw as? String { return s }
        if let n = raw as? NSNumber { return n.stringValue }
        return nil
    }
}

// MARK: - Non-Activating Floating Panel

private final class DashboardPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - HoverDashboard Controller

final class HoverDashboard: NSObject {
    var onCommand: ((String) -> Void)?

    private weak var statusButton: NSStatusBarButton?
    private var onHoverCallback: (() -> Void)?

    private var panel: DashboardPanel?
    private var visualEffectView: NSVisualEffectView?
    private var canvasView: DashboardCanvasView?

    private var breezeTimer: Timer?
    private var localMouseMonitor: Any?
    private var globalMouseMonitor: Any?

    private var snapshot = DashboardSnapshot()
    private var commandStatusMessage: String?
    private var isCommandBusy: Bool = false

    override init() {
        super.init()
        setupObservers()
    }

    deinit {
        removeClickOutsideMonitors()
        breezeTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    func attach(to button: NSStatusBarButton, onHover: @escaping () -> Void) {
        self.statusButton = button
        self.onHoverCallback = onHover
        ensurePanel()
    }

    func toggle() {
        if isPanelOnScreen {
            dismiss()
        } else {
            showPanel(triggerRefresh: true)
        }
    }

    // `isVisible` alone stays true for a panel the user cannot see (app launched or
    // set hidden, another Space, off every display), so ask the window server too.
    private var isPanelOnScreen: Bool {
        guard let panel = panel, panel.isVisible, !NSApp.isHidden, panel.isOnActiveSpace,
              NSScreen.screens.contains(where: { $0.frame.intersects(panel.frame) }),
              panel.windowNumber > 0 else { return false }
        // Our own window only; the on-screen key is absent when it is not displayed.
        let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(panel.windowNumber)) as? [[String: Any]]
        return info?.first?[kCGWindowIsOnscreen as String] as? Bool ?? false
    }

    func dismiss() {
        canvasView?.cancelPendingSeatCycle()
        removeClickOutsideMonitors()
        stopBreezeAnimation()
        panel?.orderOut(nil)
    }

    func seatCommandFinished(success: Bool) {
        let apply: () -> Void = { [weak self] in
            self?.canvasView?.finishPendingSeatCommand(success: success)
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }

    func chargeLimitCommandFinished(success: Bool) {
        let apply: () -> Void = { [weak self] in
            self?.canvasView?.finishChargeLimitCommand(success: success)
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }

    func update(data: Data?, measured: Date?, stale: Bool, message: String?, started: Date?, count: Int) {
        snapshot = DashboardSnapshot.parse(
            data: data,
            measured: measured,
            stale: stale,
            message: message,
            started: started,
            count: count
        )
        canvasView?.snapshot = snapshot
        canvasView?.clearPendingChargePreviewIfSnapshotMatches()
        if let panel = panel, panel.isVisible {
            layoutPanelForCurrentButton()
        }
        syncBreezeAnimation()
        canvasView?.needsDisplay = true
    }

    func commandStatus(_ message: String, busy: Bool) {
        let apply: () -> Void = { [weak self] in
            guard let self = self else { return }
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            self.commandStatusMessage = trimmed.isEmpty ? nil : trimmed
            self.isCommandBusy = busy
            self.canvasView?.commandStatusMessage = self.commandStatusMessage
            self.canvasView?.isCommandBusy = busy
            if let panel = self.panel, panel.isVisible {
                self.layoutPanelForCurrentButton()
            }
            self.canvasView?.needsDisplay = true
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }

    internal func renderCurrentImage() -> NSImage? {
        ensurePanel()
        guard let canvas = canvasView else { return nil }
        let logicalSize = NSSize(width: DashboardCanvasView.logicalWidth, height: canvas.requiredLogicalHeight())
        let previousScale = canvas.renderScale
        let previousFrame = canvas.frame
        canvas.renderScale = 1.0
        canvas.frame = NSRect(origin: .zero, size: logicalSize)
        guard let rep = canvas.bitmapImageRepForCachingDisplay(in: canvas.bounds) else {
            canvas.renderScale = previousScale
            canvas.frame = previousFrame
            return nil
        }
        let targetAppearance = NSApp.appearance ?? NSApp.effectiveAppearance
        targetAppearance.performAsCurrentDrawingAppearance {
            canvas.cacheDisplay(in: canvas.bounds, to: rep)
        }
        canvas.renderScale = previousScale
        canvas.frame = previousFrame
        let img = NSImage(size: logicalSize)
        img.addRepresentation(rep)
        return img
    }

    // MARK: - Observers

    private func setupObservers() {
        let nc = NotificationCenter.default
        nc.addObserver(
            self,
            selector: #selector(handleMenuDidBeginTracking(_:)),
            name: NSMenu.didBeginTrackingNotification,
            object: nil
        )
        nc.addObserver(
            self,
            selector: #selector(handlePreviewNotification(_:)),
            name: Notification.Name("TMBPreview"),
            object: nil
        )
    }

    @objc private func handleMenuDidBeginTracking(_ note: Notification) {
        dismiss()
    }

    @objc private func handlePreviewNotification(_ note: Notification) {
        let showBlock: () -> Void = { [weak self] in
            self?.showPanel(triggerRefresh: true)
        }
        if Thread.isMainThread {
            showBlock()
        } else {
            DispatchQueue.main.async(execute: showBlock)
        }
    }

    // MARK: - Panel Setup & Layout

    private func ensurePanel() {
        if panel != nil { return }

        let initialRect = NSRect(x: 0, y: 0, width: DashboardCanvasView.logicalWidth, height: 664)
        let p = DashboardPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .statusBar
        p.hidesOnDeactivate = false
        p.canHide = false // A hidden app (e.g. `open -j`) must still show the panel.
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovable = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let vfx = NSVisualEffectView(frame: initialRect)
        vfx.autoresizingMask = [.width, .height]
        vfx.material = .popover
        vfx.blendingMode = .behindWindow
        vfx.state = .active
        vfx.wantsLayer = true
        vfx.layer?.backgroundColor = NSColor.clear.cgColor
        vfx.layer?.cornerRadius = 18
        vfx.layer?.masksToBounds = true
        vfx.maskImage = Self.roundedMaskImage(cornerRadius: 18)

        let canvas = DashboardCanvasView(frame: initialRect)
        canvas.autoresizingMask = [.width, .height]
        canvas.wantsLayer = true
        canvas.layer?.backgroundColor = NSColor.clear.cgColor
        canvas.layer?.cornerRadius = 18
        canvas.layer?.masksToBounds = true
        canvas.snapshot = snapshot
        canvas.commandStatusMessage = commandStatusMessage
        canvas.isCommandBusy = isCommandBusy
        canvas.onCommand = { [weak self] command in
            guard let self = self, !self.isCommandBusy else { return }
            self.onCommand?(command)
        }
        canvas.onLayoutNeeded = { [weak self] in
            guard let self = self, let panel = self.panel, panel.isVisible else { return }
            self.layoutPanelForCurrentButton()
        }
        vfx.addSubview(canvas)

        p.contentView = vfx

        self.panel = p
        self.visualEffectView = vfx
        self.canvasView = canvas
    }

    private func buttonScreenRect() -> NSRect? {
        guard let button = statusButton, let window = button.window else { return nil }
        let inWindow = button.convert(button.bounds, to: nil)
        return window.convertToScreen(inWindow)
    }

    private func layoutPanelForCurrentButton() {
        guard let panel = panel, let canvas = canvasView else { return }

        let logicalWidth = DashboardCanvasView.logicalWidth
        let logicalHeight = canvas.requiredLogicalHeight()

        let btnRect = buttonScreenRect()
        let screen: NSScreen? = {
            if let r = btnRect {
                let mid = NSPoint(x: r.midX, y: r.midY)
                if let match = NSScreen.screens.first(where: { $0.frame.contains(mid) }) {
                    return match
                }
            }
            return statusButton?.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
        }()

        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let edgeMargin: CGFloat = 10
        let gapBelowButton: CGFloat = 6

        let maxAllowedHeight = max(240, visible.height - edgeMargin * 2)
        let maxAllowedWidth = max(240, visible.width - edgeMargin * 2)
        let scale = min(1.0, min(maxAllowedHeight / logicalHeight, maxAllowedWidth / logicalWidth))

        let finalWidth = floor(logicalWidth * scale)
        let finalHeight = floor(logicalHeight * scale)

        canvas.renderScale = scale

        let originX: CGFloat
        let originY: CGFloat
        if let r = btnRect {
            let desiredX = r.midX - finalWidth / 2.0
            originX = min(max(desiredX, visible.minX + edgeMargin), visible.maxX - finalWidth - edgeMargin)
            let desiredY = r.minY - gapBelowButton - finalHeight
            originY = min(max(desiredY, visible.minY + edgeMargin), visible.maxY - finalHeight - edgeMargin)
        } else {
            originX = visible.maxX - finalWidth - 20
            originY = visible.maxY - finalHeight - 20
        }

        let targetFrame = NSRect(x: originX, y: originY, width: finalWidth, height: finalHeight)
        if panel.frame != targetFrame {
            panel.setFrame(targetFrame, display: true)
            panel.invalidateShadow()
        }
        canvas.frame = NSRect(origin: .zero, size: targetFrame.size)
        let scaledRadius = 18 * scale
        visualEffectView?.layer?.cornerRadius = scaledRadius
        visualEffectView?.maskImage = Self.roundedMaskImage(cornerRadius: scaledRadius)
        canvas.layer?.cornerRadius = scaledRadius
    }

    private static func roundedMaskImage(cornerRadius: CGFloat) -> NSImage {
        let radius = max(1, cornerRadius)
        let edge = radius * 2 + 2
        let size = NSSize(width: edge, height: edge)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    // MARK: - Click-Outside Dismissal & Panel Visibility

    private func installClickOutsideMonitors() {
        if globalMouseMonitor == nil {
            globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] event in
                self?.handleOutsideMouseDown(event: event)
            }
        }
        if localMouseMonitor == nil {
            localMouseMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] event in
                self?.handleOutsideMouseDown(event: event)
                return event
            }
        }
    }

    private func removeClickOutsideMonitors() {
        if let monitor = localMouseMonitor {
            NSEvent.removeMonitor(monitor)
            localMouseMonitor = nil
        }
        if let monitor = globalMouseMonitor {
            NSEvent.removeMonitor(monitor)
            globalMouseMonitor = nil
        }
    }

    private func handleOutsideMouseDown(event: NSEvent) {
        guard let panel = panel, panel.isVisible else {
            removeClickOutsideMonitors()
            return
        }
        if event.window === panel {
            return
        }
        let mouseLocation = NSEvent.mouseLocation
        if panel.frame.contains(mouseLocation) {
            return
        }
        if let btnRect = buttonScreenRect(), btnRect.contains(mouseLocation) {
            return
        }
        dismiss()
    }

    private func showPanel(triggerRefresh: Bool) {
        ensurePanel()
        let wasVisible = isPanelOnScreen
        if NSApp.isHidden {
            NSApp.unhideWithoutActivation()
        }
        // Ordered in but not displayed: order the same panel out so it is placed afresh.
        if !wasVisible && panel?.isVisible == true {
            panel?.orderOut(nil)
        }
        layoutPanelForCurrentButton()
        canvasView?.needsDisplay = true
        panel?.orderFrontRegardless()
        installClickOutsideMonitors()
        syncBreezeAnimation()
        if triggerRefresh && !wasVisible {
            onHoverCallback?()
        }
    }

    private func syncBreezeAnimation() {
        let visible = panel?.isVisible == true
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if visible && snapshot.isBreezeActive && !reduceMotion {
            if breezeTimer == nil {
                let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
                    guard let self = self, let canvas = self.canvasView else { return }
                    if self.panel?.isVisible != true || !self.snapshot.isBreezeActive || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                        self.stopBreezeAnimation()
                        return
                    }
                    canvas.breezePhase = (canvas.breezePhase + 0.018).truncatingRemainder(dividingBy: 1.0)
                }
                RunLoop.main.add(timer, forMode: .common)
                breezeTimer = timer
            }
        } else {
            stopBreezeAnimation()
            if reduceMotion {
                canvasView?.breezePhase = 0.5
            }
        }
    }

    private func stopBreezeAnimation() {
        breezeTimer?.invalidate()
        breezeTimer = nil
    }
}

// MARK: - Custom Flipped Dashboard View

private final class DashboardCanvasView: NSView {
    static let logicalWidth: CGFloat = 456
    private static let milesToKm: Double = 1.609344
    private static let monthlyRequestCap: Int = 3900
    private static let chargeLimitMin = 50
    private static let chargeLimitMax = 100
    private static let chargeLimitStep = 5

    private enum ControlTarget: Equatable {
        case winterButton
        case climatePowerButton
        case tempSlider
        case chargeLimitBar
        case steeringWheel
        case seat(Int) // 0..5
    }

    private enum SeatCyclePhase: Equatable {
        case automaticBeforeHeat
        case offBeforeHeat
        case heat(Int)      // 1..3
        case automaticBeforeCool
        case offBeforeCool
        case cool(Int)      // 1..3 (front only)
    }

    private struct PendingSeatCycle {
        let seatIndex: Int
        let initialPhase: SeatCyclePhase
        var currentPhase: SeatCyclePhase
        let baselineTimestamp: Double?
        let baselineAuto: Bool?
        let baselineHeat: Int?
        let baselineFan: Int?
        var inFlight: Bool = false
    }

    var snapshot = DashboardSnapshot() {
        didSet {
            reconcilePendingSeatCycleWithNewSnapshot()
            needsDisplay = true
        }
    }
    var renderScale: CGFloat = 1.0 {
        didSet { needsDisplay = true }
    }
    var breezePhase: CGFloat = 0.35 {
        didSet { needsDisplay = true }
    }
    var commandStatusMessage: String? {
        didSet { needsDisplay = true }
    }
    var isCommandBusy: Bool = false {
        didSet {
            if isCommandBusy {
                pressedTarget = nil
                isDraggingTempSlider = false
                sliderDragTemp = nil
                sliderInitialTemp = nil
                sliderDragCancelled = false
                isDraggingChargeLimit = false
                chargeDragMoved = false
                chargeDragValue = nil
                chargeDragStartValue = nil
            }
            updateCursorAndTooltip(for: hoveredTarget)
            needsDisplay = true
        }
    }
    var onCommand: ((String) -> Void)?
    var onLayoutNeeded: (() -> Void)?

    private var hoveredTarget: ControlTarget?
    private var pressedTarget: ControlTarget?
    private var pendingSeatCycle: PendingSeatCycle?
    private var seatRememberedPhase: [Int: SeatCyclePhase] = [:]
    private var seatDebounceTimer: Timer?
    private var commandLockoutUntil: Date?
    private var isDraggingTempSlider: Bool = false
    private var sliderDragTemp: Int?
    private var sliderInitialTemp: Int?
    private var sliderDragCancelled: Bool = false
    private var isDraggingChargeLimit: Bool = false
    private var chargeDragMoved: Bool = false
    private var chargeDragValue: Int?
    private var chargeDragStartValue: Int?
    private var chargePendingValue: Int?
    private var chargeRollbackValue: Int?
    private var hoverTrackingArea: NSTrackingArea?

    private var isInteractionDisabled: Bool {
        if isCommandBusy { return true }
        if let until = commandLockoutUntil, Date() < until { return true }
        return false
    }

    private func emitCommand(_ command: String) {
        guard !isInteractionDisabled else { return }
        commandLockoutUntil = Date().addingTimeInterval(2.0)
        updateCursorAndTooltip(for: hoveredTarget)
        needsDisplay = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.05) { [weak self] in
            guard let self = self else { return }
            self.updateCursorAndTooltip(for: self.hoveredTarget)
            self.needsDisplay = true
        }
        onCommand?(command)
    }

    private func isPhysicallySamePhase(_ a: SeatCyclePhase, _ b: SeatCyclePhase) -> Bool {
        switch (a, b) {
        case (.automaticBeforeHeat, .automaticBeforeHeat),
             (.automaticBeforeHeat, .automaticBeforeCool),
             (.automaticBeforeCool, .automaticBeforeHeat),
             (.automaticBeforeCool, .automaticBeforeCool):
            return true
        case (.offBeforeHeat, .offBeforeHeat),
             (.offBeforeHeat, .offBeforeCool),
             (.offBeforeCool, .offBeforeHeat),
             (.offBeforeCool, .offBeforeCool):
            return true
        case (.heat(let l1), .heat(let l2)):
            return l1 == l2
        case (.cool(let l1), .cool(let l2)):
            return l1 == l2
        default:
            return false
        }
    }

    private func phaseMatchesActualState(_ phase: SeatCyclePhase, seatIndex index: Int) -> Bool {
        let isFront = (index == 0 || index == 1)
        if isFront, seatAutoState(for: index) == true {
            return phase == .automaticBeforeHeat || phase == .automaticBeforeCool
        }
        if let heat = seatHeatValue(for: index), heat > 0 {
            return phase == .heat(min(3, max(1, heat)))
        }
        if isFront, let fan = seatCoolValue(for: index), fan > 0 {
            return phase == .cool(min(3, max(1, fan)))
        }
        return phase == .offBeforeHeat || phase == .offBeforeCool
    }

    private func currentSeededPhase(for index: Int) -> SeatCyclePhase {
        let isFront = (index == 0 || index == 1)
        if isFront, seatAutoState(for: index) == true {
            if let remembered = seatRememberedPhase[index],
               remembered == .automaticBeforeHeat || remembered == .automaticBeforeCool {
                return remembered
            }
            return .automaticBeforeHeat
        }
        if let heat = seatHeatValue(for: index), heat > 0 {
            return .heat(min(3, max(1, heat)))
        }
        if isFront, let fan = seatCoolValue(for: index), fan > 0 {
            return .cool(min(3, max(1, fan)))
        }
        if isFront {
            if let remembered = seatRememberedPhase[index],
               remembered == .offBeforeHeat || remembered == .offBeforeCool {
                return remembered
            }
            return .offBeforeHeat
        }
        return .offBeforeHeat
    }

    private func nextPhase(after phase: SeatCyclePhase, supportsCooling: Bool) -> SeatCyclePhase {
        if supportsCooling {
            switch phase {
            case .automaticBeforeHeat:
                return .offBeforeHeat
            case .offBeforeHeat:
                return .heat(1)
            case .heat(let level):
                return level < 3 ? .heat(level + 1) : .automaticBeforeCool
            case .automaticBeforeCool:
                return .offBeforeCool
            case .offBeforeCool:
                return .cool(1)
            case .cool(let level):
                return level < 3 ? .cool(level + 1) : .automaticBeforeHeat
            }
        } else {
            switch phase {
            case .offBeforeHeat, .offBeforeCool, .automaticBeforeHeat, .automaticBeforeCool:
                return .heat(1)
            case .heat(let level):
                return level < 3 ? .heat(level + 1) : .offBeforeHeat
            case .cool:
                return .heat(1)
            }
        }
    }

    private func seatCommandString(for index: Int, phase: SeatCyclePhase) -> String {
        switch phase {
        case .automaticBeforeHeat, .automaticBeforeCool:
            return "auto:\(index):1"
        case .heat(let level):
            return "heat:\(index):\(level)"
        case .offBeforeHeat:
            return "heat:\(index):0"
        case .cool(let level):
            return "cool:\(index):\(level)"
        case .offBeforeCool:
            return "cool:\(index):0"
        }
    }

    private func seatPhaseKoreanLabel(_ phase: SeatCyclePhase) -> String {
        switch phase {
        case .automaticBeforeHeat, .automaticBeforeCool:
            return "자동"
        case .heat(let level):
            return "열선 \(level)단"
        case .offBeforeHeat, .offBeforeCool:
            return "끄기"
        case .cool(let level):
            return "통풍 \(level)단"
        }
    }

    private func handleSeatClick(_ index: Int) {
        guard !isCommandBusy else { return }
        if let existing = pendingSeatCycle, existing.seatIndex != index {
            cancelPendingSeatCycle()
        }
        let supportsCooling = Self.seatSpecs[index].supportsCooling
        if var cycle = pendingSeatCycle, cycle.seatIndex == index {
            guard !cycle.inFlight else { return }
            cycle.currentPhase = nextPhase(after: cycle.currentPhase, supportsCooling: supportsCooling)
            pendingSeatCycle = cycle
        } else {
            let initial = currentSeededPhase(for: index)
            let isInitiallyOffWithoutHistory = supportsCooling
                && seatRememberedPhase[index] == nil
                && (initial == .offBeforeHeat || initial == .offBeforeCool)
            let next = isInitiallyOffWithoutHistory
                ? .automaticBeforeHeat
                : nextPhase(after: initial, supportsCooling: supportsCooling)
            pendingSeatCycle = PendingSeatCycle(
                seatIndex: index,
                initialPhase: initial,
                currentPhase: next,
                baselineTimestamp: snapshot.climateTimestamp,
                baselineAuto: seatAutoState(for: index),
                baselineHeat: seatHeatValue(for: index),
                baselineFan: seatCoolValue(for: index),
                inFlight: false
            )
        }
        scheduleSeatDebounceTimer()
        needsDisplay = true
    }

    private func scheduleSeatDebounceTimer() {
        seatDebounceTimer?.invalidate()
        let timer = Timer(timeInterval: 0.8, repeats: false) { [weak self] _ in
            self?.firePendingSeatCommand()
        }
        RunLoop.main.add(timer, forMode: .common)
        seatDebounceTimer = timer
    }

    private func firePendingSeatCommand() {
        seatDebounceTimer?.invalidate()
        seatDebounceTimer = nil
        guard var cycle = pendingSeatCycle, !cycle.inFlight else { return }
        guard !isCommandBusy else {
            pendingSeatCycle = nil
            needsDisplay = true
            return
        }
        if isPhysicallySamePhase(cycle.currentPhase, cycle.initialPhase) {
            seatRememberedPhase[cycle.seatIndex] = cycle.currentPhase
            pendingSeatCycle = nil
            needsDisplay = true
            return
        }
        cycle.inFlight = true
        pendingSeatCycle = cycle
        let cmd = seatCommandString(for: cycle.seatIndex, phase: cycle.currentPhase)
        onCommand?(cmd)
    }

    func cancelPendingSeatCycle() {
        seatDebounceTimer?.invalidate()
        seatDebounceTimer = nil
        if pendingSeatCycle != nil {
            pendingSeatCycle = nil
            needsDisplay = true
        }
    }

    func finishPendingSeatCommand(success: Bool) {
        seatDebounceTimer?.invalidate()
        seatDebounceTimer = nil
        guard let cycle = pendingSeatCycle else { return }
        if success {
            seatRememberedPhase[cycle.seatIndex] = cycle.currentPhase
        }
        pendingSeatCycle = nil
        needsDisplay = true
    }

    func finishChargeLimitCommand(success: Bool) {
        if success {
            chargePendingValue = nil
            chargeRollbackValue = nil
            needsDisplay = true
            return
        }
        if let rollback = chargeRollbackValue {
            chargePendingValue = rollback == snapshot.chargeLimitSOC ? nil : rollback
        } else {
            chargePendingValue = nil
        }
        chargeRollbackValue = nil
        needsDisplay = true
    }

    func clearPendingChargePreviewIfSnapshotMatches() {
        guard let pending = chargePendingValue,
              let limit = snapshot.chargeLimitSOC,
              pending == limit else { return }
        chargePendingValue = nil
        chargeRollbackValue = nil
        needsDisplay = true
    }

    private func reconcilePendingSeatCycleWithNewSnapshot() {
        guard let cycle = pendingSeatCycle, !cycle.inFlight else { return }
        let idx = cycle.seatIndex
        guard let newTs = snapshot.climateTimestamp,
              let oldTs = cycle.baselineTimestamp,
              newTs > oldTs else {
            return
        }
        let changed = (seatAutoState(for: idx) != cycle.baselineAuto)
            || (seatHeatValue(for: idx) != cycle.baselineHeat)
            || (seatCoolValue(for: idx) != cycle.baselineFan)
        if changed {
            if phaseMatchesActualState(cycle.currentPhase, seatIndex: idx) {
                return
            }
            cancelPendingSeatCycle()
        }
    }

    private lazy var carImage: NSImage? = {
        guard let url = Bundle.main.url(forResource: "YL", withExtension: "png") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }()

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = hoverTrackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    private func logicalPoint(from event: NSEvent) -> NSPoint {
        let viewPt = convert(event.locationInWindow, from: nil)
        let scale = max(renderScale, 0.001)
        return NSPoint(x: viewPt.x / scale, y: viewPt.y / scale)
    }

    private func headerHeight() -> CGFloat {
        return 42 + (hasStatusBanner ? 22 : 0)
    }

    private func heroTopY() -> CGFloat {
        return 20 + headerHeight() + 10
    }

    private func currentCarRect() -> NSRect {
        let carW: CGFloat = 148
        let carH: CGFloat = 334
        let heroY = heroTopY()
        let heroHeight: CGFloat = 342
        return NSRect(
            x: (Self.logicalWidth - carW) / 2.0,
            y: heroY + (heroHeight - carH) / 2.0,
            width: carW,
            height: carH
        )
    }

    private func steeringWheelHitRect(in carRect: NSRect) -> NSRect {
        let center = NSPoint(
            x: carRect.minX + carRect.width * 0.32,
            y: carRect.minY + carRect.height * 0.31
        )
        return NSRect(x: center.x - 11, y: center.y - 11, width: 22, height: 22)
    }

    private static let seatSpecs: [(name: String, rx: CGFloat, ry: CGFloat, supportsCooling: Bool)] = [
        ("운전석", 0.33, 0.40, true),
        ("조수석", 0.67, 0.40, true),
        ("2열 왼쪽", 0.33, 0.60, false),
        ("2열 오른쪽", 0.67, 0.60, false),
        ("3열 왼쪽", 0.41, 0.76, false),
        ("3열 오른쪽", 0.59, 0.76, false)
    ]

    private static let seatCushionNormalizedRects: [(minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat)] = [
        (0.209, 0.446, 0.329, 0.482), // 운전석
        (0.554, 0.791, 0.329, 0.482), // 조수석
        (0.182, 0.446, 0.509, 0.692), // 2열 왼쪽
        (0.554, 0.818, 0.509, 0.692), // 2열 오른쪽
        (0.250, 0.493, 0.695, 0.859), // 3열 왼쪽
        (0.507, 0.750, 0.695, 0.859)  // 3열 오른쪽
    ]

    private func seatHitRect(index: Int, in carRect: NSRect) -> NSRect {
        let r = Self.seatCushionNormalizedRects[index]
        return NSRect(
            x: carRect.minX + carRect.width * r.minX,
            y: carRect.minY + carRect.height * r.minY,
            width: carRect.width * (r.maxX - r.minX),
            height: carRect.height * (r.maxY - r.minY)
        )
    }

    private func climateRowRect() -> NSRect {
        let padX: CGFloat = 22
        let y = heroTopY() + 342 + 8
        return NSRect(x: padX, y: y, width: Self.logicalWidth - padX * 2, height: 20)
    }

    private func tempSliderRowRect() -> NSRect {
        let padX: CGFloat = 22
        let y = climateRowRect().maxY + 6
        return NSRect(x: padX, y: y, width: Self.logicalWidth - padX * 2, height: 22)
    }

    private func climatePowerButtonRect() -> NSRect {
        let row = tempSliderRowRect()
        return NSRect(x: row.maxX - 64, y: row.minY, width: 64, height: 22)
    }

    private func tempSliderTrackRect() -> NSRect {
        let row = tempSliderRowRect()
        let leftEdge = row.minX + 62
        let rightEdge = climatePowerButtonRect().minX - 10
        let trackW: CGFloat = 160
        let trackX = leftEdge + max(0, (rightEdge - leftEdge - trackW) / 2.0)
        return NSRect(x: trackX, y: row.midY - 2, width: trackW, height: 4)
    }

    private func tempSliderHitRect() -> NSRect {
        let track = tempSliderTrackRect()
        return NSRect(x: track.minX - 10, y: tempSliderRowRect().minY, width: track.width + 20, height: tempSliderRowRect().height)
    }

    private func chargeSectionTopY() -> CGFloat {
        let statusExtra: CGFloat = hasCommandStatus ? 22 : 0
        return winterButtonRect().maxY + 10 + statusExtra + 14
    }

    private func chargeBarRect() -> NSRect {
        let padX: CGFloat = 22
        return NSRect(
            x: padX,
            y: chargeSectionTopY() + 46,
            width: Self.logicalWidth - padX * 2,
            height: 10
        )
    }

    private func chargeBarHitRect() -> NSRect {
        // Invisible padding around the existing bar; drawing geometry stays untouched.
        let bar = chargeBarRect()
        return NSRect(x: bar.minX - 12, y: bar.minY - 9, width: bar.width + 24, height: bar.height + 18)
    }

    private func seatAutoState(for index: Int) -> Bool? {
        switch index {
        case 0: return snapshot.autoSeatClimateLeft
        case 1: return snapshot.autoSeatClimateRight
        default: return nil
        }
    }

    private func winterButtonRect() -> NSRect {
        let padX: CGFloat = 22
        let y = tempSliderRowRect().maxY + 8
        return NSRect(x: padX, y: y, width: 94, height: 26)
    }

    private func currentDriverTempInt() -> Int? {
        guard let t = snapshot.driverTempSetting else { return nil }
        return min(28, max(16, Int(t.rounded())))
    }

    private func snappedTemp(at logicalPt: NSPoint) -> Int {
        let track = tempSliderTrackRect()
        let ratio = min(1.0, max(0.0, (logicalPt.x - track.minX) / max(1.0, track.width)))
        let raw = 16.0 + ratio * 12.0
        return min(28, max(16, Int(raw.rounded())))
    }

    private func snappedChargeLimit(at logicalPt: NSPoint) -> Int {
        let bar = chargeBarRect()
        let ratio = min(1.0, max(0.0, (logicalPt.x - bar.minX) / max(1.0, bar.width)))
        let raw = ratio * 100.0
        // Magnetic 5% increments; the fallback range applies when the vehicle reports no narrower bounds.
        let snapped = Int((raw / Double(Self.chargeLimitStep)).rounded()) * Self.chargeLimitStep
        return min(Self.chargeLimitMax, max(Self.chargeLimitMin, snapped))
    }

    private func hitTarget(at logicalPt: NSPoint) -> ControlTarget? {
        if winterButtonRect().contains(logicalPt) {
            return .winterButton
        }
        if climatePowerButtonRect().contains(logicalPt) {
            return .climatePowerButton
        }
        if tempSliderHitRect().contains(logicalPt) {
            return .tempSlider
        }
        if snapshot.chargeLimitSOC != nil && chargeBarHitRect().contains(logicalPt) {
            return .chargeLimitBar
        }
        let carRect = currentCarRect()
        if steeringWheelHitRect(in: carRect).contains(logicalPt) {
            return .steeringWheel
        }
        for idx in 0..<Self.seatSpecs.count {
            if seatHitRect(index: idx, in: carRect).contains(logicalPt) {
                return .seat(idx)
            }
        }
        return nil
    }

    private func tooltip(for target: ControlTarget?) -> String? {
        guard let target = target else { return nil }
        if isInteractionDisabled {
            return isCommandBusy ? "명령 실행 중..." : "잠시 후 다시 시도..."
        }
        switch target {
        case .winterButton:
            return "클릭하여 겨울 준비 실행 (22° · 1·2열 열선 2단 · 핸들 열선)"
        case .climatePowerButton:
            return snapshot.isClimateOn == true ? "클릭하여 공조 끄기" : "클릭하여 공조 켜기"
        case .tempSlider:
            return "드래그하거나 클릭하여 희망 온도 설정 (16~28°C)"
        case .chargeLimitBar:
            return "드래그하여 충전 목표 변경 (5% 단위, \(Self.chargeLimitMin)~\(Self.chargeLimitMax)%)"
        case .steeringWheel:
            return "클릭하여 핸들 열선 켜기/끄기"
        case .seat(let idx):
            let spec = Self.seatSpecs[idx]
            return spec.supportsCooling
                ? "\(spec.name) 클릭하여 자동·열선·통풍 순환"
                : "\(spec.name) 클릭하여 열선 순환"
        }
    }

    private func updateCursorAndTooltip(for target: ControlTarget?) {
        self.toolTip = tooltip(for: target)
        if target != nil && !isInteractionDisabled {
            NSCursor.pointingHand.set()
        } else {
            NSCursor.arrow.set()
        }
    }

    override func mouseMoved(with event: NSEvent) {
        let target = hitTarget(at: logicalPoint(from: event))
        if target != hoveredTarget {
            hoveredTarget = target
            needsDisplay = true
        }
        updateCursorAndTooltip(for: target)
    }

    override func mouseExited(with event: NSEvent) {
        if isDraggingTempSlider {
            isDraggingTempSlider = false
            sliderDragTemp = nil
            sliderInitialTemp = nil
            sliderDragCancelled = false
        }
        if hoveredTarget != nil || pressedTarget != nil {
            hoveredTarget = nil
            pressedTarget = nil
            needsDisplay = true
        }
        self.toolTip = nil
        NSCursor.arrow.set()
    }

    override func mouseDown(with event: NSEvent) {
        guard !isCommandBusy else { return }
        let pt = logicalPoint(from: event)
        guard let target = hitTarget(at: pt) else { return }
        if case .seat = target {
            // Seat cycling is only blocked by isCommandBusy, not the 2s lockout.
        } else if isInteractionDisabled {
            return
        }

        switch target {
        case .chargeLimitBar:
            guard let current = displayedChargeLimit() else { return }
            isDraggingChargeLimit = true
            chargeDragMoved = false
            chargeDragStartValue = current
            chargeDragValue = snappedChargeLimit(at: pt)
            pressedTarget = .chargeLimitBar
            needsDisplay = true
        case .tempSlider:
            cancelPendingSeatCycle()
            isDraggingTempSlider = true
            sliderInitialTemp = currentDriverTempInt()
            sliderDragCancelled = false
            sliderDragTemp = snappedTemp(at: pt)
            pressedTarget = .tempSlider
            needsDisplay = true
        default:
            pressedTarget = target
            needsDisplay = true
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let pt = logicalPoint(from: event)
        if isDraggingChargeLimit {
            let next = snappedChargeLimit(at: pt)
            if chargeDragValue != next {
                chargeDragValue = next
                chargeDragMoved = true
                needsDisplay = true
            }
            return
        }
        if isDraggingTempSlider {
            let cancelBounds = tempSliderHitRect().insetBy(dx: -24, dy: -28)
            if cancelBounds.contains(pt) {
                sliderDragCancelled = false
                let nextTemp = snappedTemp(at: pt)
                if sliderDragTemp != nextTemp {
                    sliderDragTemp = nextTemp
                    needsDisplay = true
                }
            } else {
                if !sliderDragCancelled {
                    sliderDragCancelled = true
                    sliderDragTemp = nil
                    needsDisplay = true
                }
            }
            return
        }

        guard let pressed = pressedTarget else { return }
        let inside = (hitTarget(at: pt) == pressed)
        let nextHovered: ControlTarget? = inside ? pressed : nil
        if hoveredTarget != nextHovered {
            hoveredTarget = nextHovered
            needsDisplay = true
        }
    }

    override func mouseUp(with event: NSEvent) {
        let pt = logicalPoint(from: event)

        if isDraggingChargeLimit {
            let start = chargeDragStartValue
            let final = chargeDragValue
            let moved = chargeDragMoved
            isDraggingChargeLimit = false
            chargeDragMoved = false
            chargeDragValue = nil
            chargeDragStartValue = nil
            pressedTarget = nil
            needsDisplay = true

            guard moved, let final, let start, final != start else { return }
            guard !isCommandBusy else { return }
            chargePendingValue = final
            chargeRollbackValue = start
            onCommand?("charge:\(final)")
            return
        }

        if isDraggingTempSlider {
            let cancelled = sliderDragCancelled
            let initial = sliderInitialTemp
            isDraggingTempSlider = false
            sliderDragTemp = nil
            sliderInitialTemp = nil
            sliderDragCancelled = false
            pressedTarget = nil
            needsDisplay = true

            guard !cancelled, !isInteractionDisabled else { return }
            let cancelBounds = tempSliderHitRect().insetBy(dx: -24, dy: -28)
            guard cancelBounds.contains(pt) else { return }
            let finalTemp = snappedTemp(at: pt)
            if finalTemp != initial {
                emitCommand("temp:\(finalTemp)")
            }
            return
        }

        guard let pressed = pressedTarget else { return }
        pressedTarget = nil
        needsDisplay = true
        guard !isCommandBusy else { return }
        guard hitTarget(at: pt) == pressed else { return }

        if case .seat(let idx) = pressed {
            handleSeatClick(idx)
            return
        }

        guard !isInteractionDisabled else { return }
        cancelPendingSeatCycle()

        switch pressed {
        case .winterButton:
            emitCommand("winter")
        case .climatePowerButton:
            let cmd = (snapshot.isClimateOn == true) ? "off" : "on"
            emitCommand(cmd)
        case .steeringWheel:
            let isOn = (snapshot.steeringWheelHeater == true) || ((snapshot.steeringWheelHeatLevel ?? 0) > 0)
            emitCommand(isOn ? "wheel:0" : "wheel:1")
        case .seat, .tempSlider, .chargeLimitBar:
            break
        }
    }

    private func seatHeatValue(for index: Int) -> Int? {
        switch index {
        case 0: return snapshot.seatHeaterLeft
        case 1: return snapshot.seatHeaterRight
        case 2: return snapshot.seatHeaterRearLeft
        case 3: return snapshot.seatHeaterRearRight
        case 4: return snapshot.seatHeaterThirdRowLeft
        case 5: return snapshot.seatHeaterThirdRowRight
        default: return nil
        }
    }

    private func seatCoolValue(for index: Int) -> Int? {
        switch index {
        case 0: return snapshot.seatFanFrontLeft
        case 1: return snapshot.seatFanFrontRight
        default: return nil
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    private var isDarkMode: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    // Dynamic Palette (derived from effectiveAppearance)
    private var bgTint: NSColor {
        isDarkMode
            ? NSColor(calibratedRed: 0.09, green: 0.095, blue: 0.105, alpha: 0.92)
            : NSColor(calibratedWhite: 0.985, alpha: 0.84)
    }
    private var borderColor: NSColor {
        isDarkMode
            ? NSColor(calibratedWhite: 1.0, alpha: 0.15)
            : NSColor(calibratedWhite: 0.0, alpha: 0.09)
    }
    private var dividerColor: NSColor {
        isDarkMode
            ? NSColor(calibratedWhite: 1.0, alpha: 0.14)
            : NSColor(calibratedWhite: 0.0, alpha: 0.085)
    }
    private var leaderColor: NSColor {
        isDarkMode
            ? NSColor(calibratedWhite: 0.78, alpha: 0.65)
            : NSColor(calibratedWhite: 0.35, alpha: 0.45)
    }

    private var charcoal: NSColor {
        isDarkMode
            ? NSColor(calibratedWhite: 0.96, alpha: 1.0)
            : NSColor(calibratedWhite: 0.13, alpha: 1.0)
    }
    private var secondaryText: NSColor {
        isDarkMode
            ? NSColor(calibratedWhite: 0.78, alpha: 1.0)
            : NSColor(calibratedWhite: 0.43, alpha: 1.0)
    }
    private var tertiaryText: NSColor {
        isDarkMode
            ? NSColor(calibratedWhite: 0.66, alpha: 1.0)
            : NSColor(calibratedWhite: 0.56, alpha: 1.0)
    }

    private var mint: NSColor {
        isDarkMode
            ? NSColor(calibratedRed: 0.24, green: 0.88, blue: 0.66, alpha: 1.0)
            : NSColor(calibratedRed: 0.15, green: 0.78, blue: 0.57, alpha: 1.0)
    }
    private var emerald: NSColor {
        isDarkMode
            ? NSColor(calibratedRed: 0.22, green: 0.86, blue: 0.62, alpha: 1.0)
            : NSColor(calibratedRed: 0.08, green: 0.64, blue: 0.43, alpha: 1.0)
    }
    private var calmTeal: NSColor {
        isDarkMode
            ? NSColor(calibratedRed: 0.24, green: 0.84, blue: 0.80, alpha: 1.0)
            : NSColor(calibratedRed: 0.10, green: 0.58, blue: 0.56, alpha: 1.0)
    }
    private var warningRed: NSColor {
        isDarkMode
            ? NSColor(calibratedRed: 1.0, green: 0.42, blue: 0.39, alpha: 1.0)
            : NSColor(calibratedRed: 0.85, green: 0.20, blue: 0.19, alpha: 1.0)
    }
    private var heatOrange: NSColor {
        isDarkMode
            ? NSColor(calibratedRed: 1.0, green: 0.62, blue: 0.26, alpha: 1.0)
            : NSColor(calibratedRed: 0.93, green: 0.45, blue: 0.11, alpha: 1.0)
    }
    private var coolBlue: NSColor {
        isDarkMode
            ? NSColor(calibratedRed: 0.32, green: 0.70, blue: 1.0, alpha: 1.0)
            : NSColor(calibratedRed: 0.14, green: 0.55, blue: 0.92, alpha: 1.0)
    }
    private var barTrackColor: NSColor {
        isDarkMode
            ? NSColor(calibratedWhite: 1.0, alpha: 0.15)
            : NSColor(calibratedWhite: 0.0, alpha: 0.08)
    }
    private var openWindowHollowColor: NSColor {
        isDarkMode
            ? NSColor(calibratedWhite: 0.18, alpha: 0.85)
            : NSColor(calibratedWhite: 0.97, alpha: 0.82)
    }
    private var closedDoorOpenWindowFillColor: NSColor {
        isDarkMode
            ? NSColor(calibratedRed: 0.35, green: 0.12, blue: 0.12, alpha: 0.92)
            : NSColor(calibratedRed: 1.0, green: 0.90, blue: 0.90, alpha: 0.90)
    }

    private var hasStatusBanner: Bool {
        if snapshot.stale { return true }
        if let msg = snapshot.message, !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return false
    }

    private var hasCommandStatus: Bool {
        if let msg = commandStatusMessage, !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return false
    }

    func requiredLogicalHeight() -> CGFloat {
        let bannerExtra: CGFloat = hasStatusBanner ? 22 : 0
        let statusExtra: CGFloat = hasCommandStatus ? 22 : 0
        let baseNonCharging: CGFloat = 626 + bannerExtra + statusExtra
        let chargingExtra: CGFloat = snapshot.isCharging ? 68 : 0
        return baseNonCharging + chargingExtra
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        if renderScale != 1.0 {
            ctx.scaleBy(x: renderScale, y: renderScale)
        }

        let w = Self.logicalWidth
        let h = requiredLogicalHeight()
        let fullRect = NSRect(x: 0, y: 0, width: w, height: h)

        // Frosted pearl white surface tint + fine hairline border
        let outerPath = NSBezierPath(roundedRect: fullRect, xRadius: 18, yRadius: 18)
        bgTint.setFill()
        outerPath.fill()

        let strokePath = NSBezierPath(roundedRect: fullRect.insetBy(dx: 0.5, dy: 0.5), xRadius: 17.5, yRadius: 17.5)
        borderColor.setStroke()
        strokePath.lineWidth = 1.0
        strokePath.stroke()

        let padX: CGFloat = 22
        let contentW = w - padX * 2
        var y: CGFloat = 20

        // 1. Header (no divider below)
        y = drawHeader(x: padX, y: y, width: contentW)
        y += 10

        // 2. Hero (Centered 6-seat car + side gutter callouts + lower-left charger cable)
        let heroHeight: CGFloat = 342
        drawHero(x: padX, y: y, width: contentW, height: heroHeight)
        y += heroHeight + 10

        // 3. Center Climate Row under car (status + indoor/outdoor + inline HVAC power button)
        drawClimateRow(x: padX, y: y, width: contentW)

        // 3a. Always-visible thin horizontal temperature slider (16..28°C)
        drawTempSliderRow()

        // 3b. Small understated Winter Preset Button + fixed-area seat hover/pending label beside it
        drawWinterButton(rect: winterButtonRect())
        drawSeatPreviewLabel(beside: winterButtonRect(), rightEdge: w - padX)
        y = winterButtonRect().maxY + 10

        // 3c. Optional concise command status line
        if hasCommandStatus {
            drawCommandStatus(x: padX, y: y - 4, width: contentW)
            y += 22
        }

        // Divider
        drawHairline(x: padX, y: y, width: contentW)
        y += 14

        // 4. Lower Charge Area
        drawChargeSection(x: padX, y: y, width: contentW)

        ctx.restoreGState()
    }

    // MARK: - Section 1: Header

    private func drawHeader(x: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
        // Left: Bold Model Y L + lock status underneath (no padlock icon/badge)
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 17, weight: .bold),
            .foregroundColor: charcoal
        ]
        ("Model Y L" as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: titleAttrs)

        let lockText: String
        let lockColor: NSColor
        if let locked = snapshot.locked {
            lockText = locked ? "차량 잠김" : "잠금 해제"
            lockColor = locked ? emerald : warningRed
        } else {
            lockText = "잠금 미확인"
            lockColor = tertiaryText
        }
        let lockAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: lockColor
        ]
        (lockText as NSString).draw(at: NSPoint(x: x, y: y + 23), withAttributes: lockAttrs)

        // Right top: subtle clock symbol + measured time (HH:mm:ss today, MM/dd HH:mm:ss if older)
        let timeText: String
        if let measuredDate = snapshot.effectiveMeasuredDate {
            let f = DateFormatter()
            f.calendar = Calendar.autoupdatingCurrent
            f.locale = Locale(identifier: "en_US_POSIX")
            if Calendar.autoupdatingCurrent.isDateInToday(measuredDate) {
                f.dateFormat = "HH:mm:ss"
            } else {
                f.dateFormat = "MM/dd HH:mm:ss"
            }
            timeText = f.string(from: measuredDate)
        } else {
            timeText = "측정 알 수 없음"
        }

        let timeColor = snapshot.stale ? warningRed : secondaryText
        let timeAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium),
            .foregroundColor: timeColor
        ]
        drawRightAlignedWithSymbol(
            symbolName: "clock",
            text: timeText,
            rightX: x + width,
            y: y + 3,
            symbolSize: 10.5,
            symbolColor: timeColor.withAlphaComponent(0.85),
            textAttributes: timeAttrs
        )

        // Right second line: sync symbol + 이번 달 count / 3,900회
        let numFormatter = NumberFormatter()
        numFormatter.numberStyle = .decimal
        numFormatter.locale = Locale(identifier: "en_US")
        numFormatter.usesGroupingSeparator = true
        numFormatter.groupingSeparator = ","
        numFormatter.groupingSize = 3
        let countStr = numFormatter.string(from: NSNumber(value: max(0, snapshot.count))) ?? "\(max(0, snapshot.count))"
        let capStr = numFormatter.string(from: NSNumber(value: Self.monthlyRequestCap)) ?? "3,900"
        let usageText = "이번 달 \(countStr) / \(capStr)회"
        let usageAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: tertiaryText
        ]
        drawRightAlignedWithSymbol(
            symbolName: "arrow.triangle.2.circlepath",
            text: usageText,
            rightX: x + width,
            y: y + 23,
            symbolSize: 10,
            symbolColor: tertiaryText.withAlphaComponent(0.85),
            textAttributes: usageAttrs
        )

        var nextY = y + 42

        if hasStatusBanner {
            let bannerText: String
            if let msg = snapshot.message, !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                bannerText = snapshot.stale ? "오래된 데이터 · \(msg)" : msg
            } else {
                bannerText = "오래된 데이터"
            }

            let dotRect = NSRect(x: x, y: nextY + 5, width: 6, height: 6)
            warningRed.setFill()
            NSBezierPath(ovalIn: dotRect).fill()

            let bannerAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                .foregroundColor: warningRed
            ]
            drawTruncatedText(
                bannerText,
                in: NSRect(x: x + 11, y: nextY, width: width - 11, height: 16),
                attributes: bannerAttrs
            )
            nextY += 22
        }
        return nextY
    }

    // MARK: - Section 2: Hero

    private func drawHero(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        // Large 6-seat YL cutaway car visually CENTERED horizontally at width/2
        let carW: CGFloat = 148
        let carH: CGFloat = 334
        let carRect = NSRect(
            x: (Self.logicalWidth - carW) / 2.0,
            y: y + (height - carH) / 2.0,
            width: carW,
            height: carH
        )

        if isDarkMode, let ctx = NSGraphicsContext.current?.cgContext {
            // Soft localized silvery ambient halo behind the black car body (no rectangular background)
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            let haloColors = [
                CGColor(colorSpace: colorSpace, components: [0.76, 0.82, 0.90, 0.22])!,
                CGColor(colorSpace: colorSpace, components: [0.70, 0.76, 0.86, 0.11])!,
                CGColor(colorSpace: colorSpace, components: [0.65, 0.72, 0.82, 0.03])!,
                CGColor(colorSpace: colorSpace, components: [0.65, 0.72, 0.82, 0.0])!
            ] as CFArray
            let haloLocations: [CGFloat] = [0.0, 0.48, 0.78, 1.0]
            if let gradient = CGGradient(colorsSpace: colorSpace, colors: haloColors, locations: haloLocations) {
                let rx = carRect.width * 0.68
                let ry = carRect.height * 0.56
                ctx.saveGState()
                ctx.translateBy(x: carRect.midX, y: carRect.midY)
                ctx.scaleBy(x: 1.0, y: ry / max(rx, 1.0))
                ctx.drawRadialGradient(
                    gradient,
                    startCenter: .zero,
                    startRadius: 0.0,
                    endCenter: .zero,
                    endRadius: rx,
                    options: []
                )
                ctx.restoreGState()
            }
        }

        if let img = carImage {
            if isDarkMode, let ctx = NSGraphicsContext.current?.cgContext {
                // Subtle pale silhouette shadow via the transparent PNG alpha channel
                ctx.saveGState()
                ctx.setShadow(
                    offset: .zero,
                    blur: 14.0,
                    color: NSColor(calibratedRed: 0.82, green: 0.88, blue: 0.96, alpha: 0.55).cgColor
                )
                img.draw(
                    in: carRect,
                    from: .zero,
                    operation: .sourceOver,
                    fraction: 1.0,
                    respectFlipped: true,
                    hints: [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)]
                )
                ctx.restoreGState()
            } else {
                img.draw(
                    in: carRect,
                    from: .zero,
                    operation: .sourceOver,
                    fraction: 1.0,
                    respectFlipped: true,
                    hints: [.interpolation: NSNumber(value: NSImageInterpolation.high.rawValue)]
                )
            }
        } else {
            let fallback = NSBezierPath(roundedRect: carRect.insetBy(dx: 12, dy: 4), xRadius: 34, yRadius: 34)
            NSColor(calibratedWhite: 0.16, alpha: 0.9).setFill()
            fallback.fill()
        }

        // Opening illustrations on car
        drawCarOpenings(in: carRect)

        // Subtle red flowing breeze wisps (drawn beneath seat icons)
        drawCabinBreezeWisps(in: carRect)

        // 6-seat heater/ventilation & steering wheel heat overlays
        drawSeatAndWheelOverlays(in: carRect)

        // Lower left charger port, cable, and adjacent left caption
        drawChargingPortAndCaption(in: carRect, leftMarginX: x)

        // Side gutter callouts (or calm all-closed / unknown status in right gutter)
        drawHeroSideCallouts(carRect: carRect, leftMarginX: x, rightMarginX: x + width)
    }

    private struct HeroCallout {
        let lines: [String]
        let anchor: NSPoint
        let idealY: CGFloat
    }

    private func drawHeroSideCallouts(carRect: NSRect, leftMarginX: CGFloat, rightMarginX: CGFloat) {
        let allValues: [Int?] = [
            snapshot.ft, snapshot.rt,
            snapshot.df, snapshot.fdWindow,
            snapshot.dr, snapshot.rdWindow,
            snapshot.pf, snapshot.fpWindow,
            snapshot.pr, snapshot.rpWindow
        ]
        let allConfirmedClosed = allValues.allSatisfy { $0 == 0 }
        let anyOpen = allValues.contains { ($0 ?? 0) > 0 }

        let rightGutterX = carRect.maxX + 18
        let rightGutterW = max(40, rightMarginX - rightGutterX)

        if !anyOpen {
            let lines = allConfirmedClosed ? ["문·창문", "모두 닫힘"] : ["문·창문", "상태 미확인"]
            let color = allConfirmedClosed ? secondaryText : tertiaryText
            let lineAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: .medium),
                .foregroundColor: color
            ]
            let lineH: CGFloat = 17
            let startY = carRect.midY - lineH
            for (idx, line) in lines.enumerated() {
                let sz = (line as NSString).size(withAttributes: lineAttrs)
                let drawX = rightGutterX + max(0, (rightGutterW - sz.width) / 2.0)
                drawTruncatedText(
                    line,
                    in: NSRect(x: drawX, y: startY + CGFloat(idx) * lineH, width: rightGutterW, height: lineH),
                    attributes: lineAttrs
                )
            }
            return
        }

        // Build active red callouts per side, combining door + window per position
        var leftCallouts: [HeroCallout] = []
        var rightCallouts: [HeroCallout] = []

        // Left: Driver (df / fdWindow)
        if isOpen(snapshot.df) || isOpen(snapshot.fdWindow) {
            let lines = combinedOpeningLines(position: "운전석", doorOpen: isOpen(snapshot.df), windowOpen: isOpen(snapshot.fdWindow))
            let anchorX = isOpen(snapshot.df) ? (carRect.minX - 10) : (carRect.minX + 6)
            let anchorY = carRect.minY + carRect.height * 0.37
            leftCallouts.append(HeroCallout(lines: lines, anchor: NSPoint(x: anchorX, y: anchorY), idealY: anchorY))
        }

        // Left: 2nd row left (dr / rdWindow)
        if isOpen(snapshot.dr) || isOpen(snapshot.rdWindow) {
            let lines = combinedOpeningLines(position: "2열 왼쪽", doorOpen: isOpen(snapshot.dr), windowOpen: isOpen(snapshot.rdWindow))
            let anchorX = isOpen(snapshot.dr) ? (carRect.minX - 10) : (carRect.minX + 6)
            let anchorY = carRect.minY + carRect.height * 0.62
            leftCallouts.append(HeroCallout(lines: lines, anchor: NSPoint(x: anchorX, y: anchorY), idealY: anchorY))
        }

        // Right: Frunk (ft)
        if isOpen(snapshot.ft) {
            let anchor = NSPoint(x: carRect.maxX - 24, y: carRect.minY + carRect.height * 0.09)
            rightCallouts.append(HeroCallout(lines: ["프렁크 열림"], anchor: anchor, idealY: carRect.minY + 26))
        }

        // Right: Passenger (pf / fpWindow)
        if isOpen(snapshot.pf) || isOpen(snapshot.fpWindow) {
            let lines = combinedOpeningLines(position: "조수석", doorOpen: isOpen(snapshot.pf), windowOpen: isOpen(snapshot.fpWindow))
            let anchorX = isOpen(snapshot.pf) ? (carRect.maxX + 10) : (carRect.maxX - 6)
            let anchorY = carRect.minY + carRect.height * 0.37
            rightCallouts.append(HeroCallout(lines: lines, anchor: NSPoint(x: anchorX, y: anchorY), idealY: anchorY))
        }

        // Right: 2nd row right (pr / rpWindow)
        if isOpen(snapshot.pr) || isOpen(snapshot.rpWindow) {
            let lines = combinedOpeningLines(position: "2열 오른쪽", doorOpen: isOpen(snapshot.pr), windowOpen: isOpen(snapshot.rpWindow))
            let anchorX = isOpen(snapshot.pr) ? (carRect.maxX + 10) : (carRect.maxX - 6)
            let anchorY = carRect.minY + carRect.height * 0.62
            rightCallouts.append(HeroCallout(lines: lines, anchor: NSPoint(x: anchorX, y: anchorY), idealY: anchorY))
        }

        // Right: Trunk (rt)
        if isOpen(snapshot.rt) {
            let anchor = NSPoint(x: carRect.maxX - 24, y: carRect.minY + carRect.height * 0.93)
            rightCallouts.append(HeroCallout(lines: ["트렁크 열림"], anchor: anchor, idealY: carRect.maxY - 26))
        }

        // Reserve lower-left area for charger cable/caption so left callouts never overlap it
        let leftMaxY = carRect.minY + carRect.height * 0.74
        drawCalloutColumn(
            callouts: leftCallouts,
            isLeft: true,
            gutterMinX: leftMarginX,
            gutterMaxX: carRect.minX - 24,
            minY: carRect.minY + 14,
            maxY: leftMaxY
        )
        drawCalloutColumn(
            callouts: rightCallouts,
            isLeft: false,
            gutterMinX: carRect.maxX + 24,
            gutterMaxX: rightMarginX,
            minY: carRect.minY + 14,
            maxY: carRect.maxY - 14
        )
    }

    private func combinedOpeningLines(position: String, doorOpen: Bool, windowOpen: Bool) -> [String] {
        if doorOpen && windowOpen {
            return [position, "문·창문 열림"]
        } else if doorOpen {
            return ["\(position) 열림"]
        } else {
            return [position, "창문 열림"]
        }
    }

    private func drawCalloutColumn(
        callouts: [HeroCallout],
        isLeft: Bool,
        gutterMinX: CGFloat,
        gutterMaxX: CGFloat,
        minY: CGFloat,
        maxY: CGFloat
    ) {
        guard !callouts.isEmpty else { return }
        let sorted = callouts.sorted { $0.idealY < $1.idealY }
        let lineH: CGFloat = 14.5
        let gap: CGFloat = 10.0

        // Compute block heights and resolve vertical overlaps
        let heights = sorted.map { CGFloat($0.lines.count) * lineH }
        var centers = sorted.map { $0.idealY }

        // Forward pass: push down overlapping items
        for i in 0..<centers.count {
            let halfH = heights[i] / 2.0
            if i == 0 {
                centers[i] = max(minY + halfH, centers[i])
            } else {
                let prevBottom = centers[i - 1] + heights[i - 1] / 2.0
                centers[i] = max(centers[i], prevBottom + gap + halfH)
            }
        }
        // Backward pass: pull up if exceeding maxY
        if let lastIdx = centers.indices.last {
            let lastHalfH = heights[lastIdx] / 2.0
            if centers[lastIdx] + lastHalfH > maxY {
                centers[lastIdx] = maxY - lastHalfH
                for i in stride(from: lastIdx - 1, through: 0, by: -1) {
                    let nextTop = centers[i + 1] - heights[i + 1] / 2.0
                    let halfH = heights[i] / 2.0
                    if centers[i] + halfH + gap > nextTop {
                        centers[i] = max(minY + halfH, nextTop - gap - halfH)
                    }
                }
            }
        }

        let gutterW = max(48, gutterMaxX - gutterMinX)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .semibold),
            .foregroundColor: warningRed
        ]

        for (idx, item) in sorted.enumerated() {
            let centerY = centers[idx]
            let blockH = heights[idx]
            let topY = centerY - blockH / 2.0

            let leaderEndX = isLeft ? (gutterMaxX + 4) : (gutterMinX - 4)
            drawLeaderLine(from: item.anchor, to: NSPoint(x: leaderEndX, y: centerY), isAlert: true)

            for (lineIdx, line) in item.lines.enumerated() {
                let lineY = topY + CGFloat(lineIdx) * lineH
                if isLeft {
                    let sz = (line as NSString).size(withAttributes: attrs)
                    if sz.width <= gutterW {
                        drawRightAligned(line, rightX: gutterMaxX, y: lineY, attributes: attrs)
                    } else {
                        drawTruncatedText(line, in: NSRect(x: gutterMinX, y: lineY, width: gutterW, height: lineH), attributes: attrs)
                    }
                } else {
                    drawTruncatedText(line, in: NSRect(x: gutterMinX, y: lineY, width: gutterW, height: lineH), attributes: attrs)
                }
            }
        }
    }

    private func drawCarOpenings(in carRect: NSRect) {
        // Front trunk (frunk: y 0.0 - 0.16)
        if isOpen(snapshot.ft) {
            drawOpenFrunk(in: carRect)
        }

        // Rear trunk (hatch: y 0.875 - 1.0)
        if isOpen(snapshot.rt) {
            drawOpenTrunk(in: carRect)
        }

        // Left Front (Driver: df / fd_window)
        if isOpen(snapshot.df) {
            drawOpenDoorPanel(
                in: carRect,
                isLeft: true,
                isFront: true,
                isWindowOpen: isOpen(snapshot.fdWindow)
            )
        } else if isOpen(snapshot.fdWindow) {
            drawClosedDoorOpenWindowIndicator(in: carRect, isLeft: true, isFront: true)
        }

        // Left Rear (2열 왼쪽: dr / rd_window)
        if isOpen(snapshot.dr) {
            drawOpenDoorPanel(
                in: carRect,
                isLeft: true,
                isFront: false,
                isWindowOpen: isOpen(snapshot.rdWindow)
            )
        } else if isOpen(snapshot.rdWindow) {
            drawClosedDoorOpenWindowIndicator(in: carRect, isLeft: true, isFront: false)
        }

        // Right Front (조수석: pf / fp_window)
        if isOpen(snapshot.pf) {
            drawOpenDoorPanel(
                in: carRect,
                isLeft: false,
                isFront: true,
                isWindowOpen: isOpen(snapshot.fpWindow)
            )
        } else if isOpen(snapshot.fpWindow) {
            drawClosedDoorOpenWindowIndicator(in: carRect, isLeft: false, isFront: true)
        }

        // Right Rear (2열 오른쪽: pr / rp_window)
        if isOpen(snapshot.pr) {
            drawOpenDoorPanel(
                in: carRect,
                isLeft: false,
                isFront: false,
                isWindowOpen: isOpen(snapshot.rpWindow)
            )
        } else if isOpen(snapshot.rpWindow) {
            drawClosedDoorOpenWindowIndicator(in: carRect, isLeft: false, isFront: false)
        }
    }

    private func drawOpenFrunk(in carRect: NSRect) {
        let minX = carRect.minX
        let minY = carRect.minY
        let w = carRect.width
        let h = carRect.height

        // Dark interior cargo cavity (y 0.02 - 0.155)
        let cavity = NSBezierPath()
        cavity.move(to: NSPoint(x: minX + w * 0.24, y: minY + h * 0.145))
        cavity.line(to: NSPoint(x: minX + w * 0.27, y: minY + h * 0.045))
        cavity.curve(
            to: NSPoint(x: minX + w * 0.73, y: minY + h * 0.045),
            controlPoint1: NSPoint(x: minX + w * 0.40, y: minY + h * 0.015),
            controlPoint2: NSPoint(x: minX + w * 0.60, y: minY + h * 0.015)
        )
        cavity.line(to: NSPoint(x: minX + w * 0.76, y: minY + h * 0.145))
        cavity.curve(
            to: NSPoint(x: minX + w * 0.24, y: minY + h * 0.145),
            controlPoint1: NSPoint(x: minX + w * 0.60, y: minY + h * 0.160),
            controlPoint2: NSPoint(x: minX + w * 0.40, y: minY + h * 0.160)
        )
        cavity.close()

        NSColor(calibratedWhite: 0.04, alpha: 0.94).setFill()
        cavity.fill()
        NSColor(calibratedWhite: 0.22, alpha: 0.65).setStroke()
        cavity.lineWidth = 0.9
        cavity.stroke()

        // Raised hood lid hinged near cowl (y ~ 0.16) lifted upward/slightly right-angled perspective
        let lid = NSBezierPath()
        lid.move(to: NSPoint(x: minX + w * 0.21, y: minY + h * 0.155))
        lid.line(to: NSPoint(x: minX + w * 0.28, y: minY + h * 0.068))
        lid.curve(
            to: NSPoint(x: minX + w * 0.78, y: minY + h * 0.055),
            controlPoint1: NSPoint(x: minX + w * 0.44, y: minY + h * 0.042),
            controlPoint2: NSPoint(x: minX + w * 0.64, y: minY + h * 0.038)
        )
        lid.line(to: NSPoint(x: minX + w * 0.80, y: minY + h * 0.148))
        lid.curve(
            to: NSPoint(x: minX + w * 0.21, y: minY + h * 0.155),
            controlPoint1: NSPoint(x: minX + w * 0.62, y: minY + h * 0.162),
            controlPoint2: NSPoint(x: minX + w * 0.39, y: minY + h * 0.165)
        )
        lid.close()

        if let grad = NSGradient(
            starting: NSColor(calibratedWhite: 0.34, alpha: 0.95),
            ending: NSColor(calibratedWhite: 0.15, alpha: 0.96)
        ) {
            grad.draw(in: lid, angle: 90)
        } else {
            NSColor(calibratedWhite: 0.22, alpha: 0.95).setFill()
            lid.fill()
        }

        // Curved red illuminated front rim on raised lid
        let rim = NSBezierPath()
        rim.move(to: NSPoint(x: minX + w * 0.28, y: minY + h * 0.068))
        rim.curve(
            to: NSPoint(x: minX + w * 0.78, y: minY + h * 0.055),
            controlPoint1: NSPoint(x: minX + w * 0.44, y: minY + h * 0.042),
            controlPoint2: NSPoint(x: minX + w * 0.64, y: minY + h * 0.038)
        )
        warningRed.withAlphaComponent(0.35).setStroke()
        rim.lineWidth = 4.2
        rim.lineCapStyle = .round
        rim.stroke()

        warningRed.setStroke()
        rim.lineWidth = 2.0
        rim.stroke()
    }

    private func drawOpenTrunk(in carRect: NSRect) {
        let minX = carRect.minX
        let minY = carRect.minY
        let w = carRect.width
        let h = carRect.height

        // Dark interior cargo cavity (y 0.875 - 0.99)
        let cavity = NSBezierPath()
        cavity.move(to: NSPoint(x: minX + w * 0.23, y: minY + h * 0.880))
        cavity.curve(
            to: NSPoint(x: minX + w * 0.77, y: minY + h * 0.880),
            controlPoint1: NSPoint(x: minX + w * 0.40, y: minY + h * 0.872),
            controlPoint2: NSPoint(x: minX + w * 0.60, y: minY + h * 0.872)
        )
        cavity.line(to: NSPoint(x: minX + w * 0.73, y: minY + h * 0.972))
        cavity.curve(
            to: NSPoint(x: minX + w * 0.27, y: minY + h * 0.972),
            controlPoint1: NSPoint(x: minX + w * 0.58, y: minY + h * 0.992),
            controlPoint2: NSPoint(x: minX + w * 0.42, y: minY + h * 0.992)
        )
        cavity.close()

        NSColor(calibratedWhite: 0.04, alpha: 0.94).setFill()
        cavity.fill()
        NSColor(calibratedWhite: 0.22, alpha: 0.65).setStroke()
        cavity.lineWidth = 0.9
        cavity.stroke()

        // Raised hatch lid hinged at y ~ 0.875, lifted up showing curved lit rear rim
        let lid = NSBezierPath()
        lid.move(to: NSPoint(x: minX + w * 0.24, y: minY + h * 0.878))
        lid.curve(
            to: NSPoint(x: minX + w * 0.80, y: minY + h * 0.882),
            controlPoint1: NSPoint(x: minX + w * 0.44, y: minY + h * 0.870),
            controlPoint2: NSPoint(x: minX + w * 0.64, y: minY + h * 0.872)
        )
        lid.line(to: NSPoint(x: minX + w * 0.77, y: minY + h * 0.960))
        lid.curve(
            to: NSPoint(x: minX + w * 0.28, y: minY + h * 0.952),
            controlPoint1: NSPoint(x: minX + w * 0.62, y: minY + h * 0.980),
            controlPoint2: NSPoint(x: minX + w * 0.42, y: minY + h * 0.972)
        )
        lid.close()

        if let grad = NSGradient(
            starting: NSColor(calibratedWhite: 0.16, alpha: 0.96),
            ending: NSColor(calibratedWhite: 0.34, alpha: 0.95)
        ) {
            grad.draw(in: lid, angle: 90)
        } else {
            NSColor(calibratedWhite: 0.23, alpha: 0.95).setFill()
            lid.fill()
        }

        // Curved red illuminated rear rim on raised hatch lid
        let rim = NSBezierPath()
        rim.move(to: NSPoint(x: minX + w * 0.28, y: minY + h * 0.952))
        rim.curve(
            to: NSPoint(x: minX + w * 0.77, y: minY + h * 0.960),
            controlPoint1: NSPoint(x: minX + w * 0.42, y: minY + h * 0.972),
            controlPoint2: NSPoint(x: minX + w * 0.62, y: minY + h * 0.980)
        )
        warningRed.withAlphaComponent(0.35).setStroke()
        rim.lineWidth = 4.2
        rim.lineCapStyle = .round
        rim.stroke()

        warningRed.setStroke()
        rim.lineWidth = 2.0
        rim.stroke()
    }

    private func drawOpenDoorPanel(in carRect: NSRect, isLeft: Bool, isFront: Bool, isWindowOpen: Bool) {
        let dir: CGFloat = isLeft ? -1.0 : 1.0
        let edgeX = isLeft ? (carRect.minX + 6) : (carRect.maxX - 6)
        let hingeY = carRect.minY + carRect.height * (isFront ? 0.285 : 0.545)
        let doorLen = carRect.height * (isFront ? 0.215 : 0.205)

        // Swung outward ~21pt to fit cleanly inside ~26pt left/right margin without clipping
        let swingOut: CGFloat = 21.0
        let outerTipX = edgeX + dir * swingOut
        let outerTipY = hingeY + doorLen * 0.86
        let innerRearX = edgeX + dir * 9.5
        let innerRearY = hingeY + doorLen * 0.96

        // Curved tapered dimensional open door panel pivoted at front hinge
        let panel = NSBezierPath()
        panel.move(to: NSPoint(x: edgeX, y: hingeY))
        panel.curve(
            to: NSPoint(x: outerTipX, y: outerTipY),
            controlPoint1: NSPoint(x: edgeX + dir * (swingOut * 0.55), y: hingeY + doorLen * 0.22),
            controlPoint2: NSPoint(x: edgeX + dir * (swingOut * 0.96), y: hingeY + doorLen * 0.56)
        )
        panel.curve(
            to: NSPoint(x: innerRearX, y: innerRearY),
            controlPoint1: NSPoint(x: outerTipX - dir * 2.5, y: outerTipY + 5.0),
            controlPoint2: NSPoint(x: innerRearX + dir * 4.0, y: innerRearY + 1.5)
        )
        panel.curve(
            to: NSPoint(x: edgeX, y: hingeY + 4.0),
            controlPoint1: NSPoint(x: edgeX + dir * 4.5, y: hingeY + doorLen * 0.62),
            controlPoint2: NSPoint(x: edgeX + dir * 1.5, y: hingeY + doorLen * 0.28)
        )
        panel.close()

        // Graphite metallic fill
        let gradAngle: CGFloat = isLeft ? 160 : 20
        if let graphite = NSGradient(colors: [
            NSColor(calibratedWhite: 0.34, alpha: 0.96),
            NSColor(calibratedWhite: 0.20, alpha: 0.97),
            NSColor(calibratedWhite: 0.13, alpha: 0.97)
        ]) {
            graphite.draw(in: panel, angle: gradAngle)
        } else {
            NSColor(calibratedWhite: 0.22, alpha: 0.96).setFill()
            panel.fill()
        }

        // Subtle dark inner border
        NSColor(calibratedWhite: 0.08, alpha: 0.75).setStroke()
        panel.lineWidth = 0.8
        panel.stroke()

        // Window glass cutout inside door panel
        let winPath = NSBezierPath()
        winPath.move(to: NSPoint(x: edgeX + dir * 4.0, y: hingeY + doorLen * 0.18))
        winPath.curve(
            to: NSPoint(x: edgeX + dir * (swingOut - 4.0), y: hingeY + doorLen * 0.74),
            controlPoint1: NSPoint(x: edgeX + dir * (swingOut * 0.52), y: hingeY + doorLen * 0.34),
            controlPoint2: NSPoint(x: edgeX + dir * (swingOut * 0.82), y: hingeY + doorLen * 0.56)
        )
        winPath.line(to: NSPoint(x: edgeX + dir * (swingOut - 9.5), y: hingeY + doorLen * 0.81))
        winPath.curve(
            to: NSPoint(x: edgeX + dir * 2.5, y: hingeY + doorLen * 0.26),
            controlPoint1: NSPoint(x: edgeX + dir * (swingOut * 0.48), y: hingeY + doorLen * 0.62),
            controlPoint2: NSPoint(x: edgeX + dir * 4.5, y: hingeY + doorLen * 0.40)
        )
        winPath.close()

        if isWindowOpen {
            // Visibly empty hollow cutout when window is open
            openWindowHollowColor.setFill()
            winPath.fill()
            warningRed.withAlphaComponent(0.85).setStroke()
            winPath.lineWidth = 1.0
            winPath.stroke()
        } else {
            // Tinted window glass cutout when window is closed
            NSColor(calibratedRed: 0.58, green: 0.68, blue: 0.78, alpha: 0.38).setFill()
            winPath.fill()
            NSColor(calibratedWhite: 0.85, alpha: 0.45).setStroke()
            winPath.lineWidth = 0.75
            winPath.stroke()
        }

        // Red illuminated outer edge
        let outerEdge = NSBezierPath()
        outerEdge.move(to: NSPoint(x: edgeX, y: hingeY))
        outerEdge.curve(
            to: NSPoint(x: outerTipX, y: outerTipY),
            controlPoint1: NSPoint(x: edgeX + dir * (swingOut * 0.55), y: hingeY + doorLen * 0.22),
            controlPoint2: NSPoint(x: edgeX + dir * (swingOut * 0.96), y: hingeY + doorLen * 0.56)
        )
        warningRed.withAlphaComponent(0.32).setStroke()
        outerEdge.lineWidth = 4.0
        outerEdge.lineCapStyle = .round
        outerEdge.stroke()

        warningRed.setStroke()
        outerEdge.lineWidth = 1.9
        outerEdge.stroke()
    }

    private func drawClosedDoorOpenWindowIndicator(in carRect: NSRect, isLeft: Bool, isFront: Bool) {
        let dir: CGFloat = isLeft ? -1.0 : 1.0
        let edgeX = isLeft ? (carRect.minX + 7.5) : (carRect.maxX - 7.5)
        let y1 = carRect.minY + carRect.height * (isFront ? 0.305 : 0.555)
        let y2 = carRect.minY + carRect.height * (isFront ? 0.495 : 0.745)

        // Vivid red cutout indicator along the side window edge
        let cutoutRect = NSRect(
            x: isLeft ? (edgeX - 4.0) : (edgeX - 0.5),
            y: y1,
            width: 4.5,
            height: y2 - y1
        )
        let cutout = NSBezierPath(roundedRect: cutoutRect, xRadius: 2.0, yRadius: 2.0)

        // Hollow bright interior + vivid red illuminated border
        closedDoorOpenWindowFillColor.setFill()
        cutout.fill()

        warningRed.withAlphaComponent(0.32).setStroke()
        cutout.lineWidth = 3.2
        cutout.stroke()

        warningRed.setStroke()
        cutout.lineWidth = 1.6
        cutout.stroke()

        // Small outward red tick markers indicating open glass
        let midY = (y1 + y2) / 2.0
        let tick = NSBezierPath()
        tick.move(to: NSPoint(x: edgeX + dir * 4.5, y: midY - 4))
        tick.line(to: NSPoint(x: edgeX + dir * 7.0, y: midY))
        tick.line(to: NSPoint(x: edgeX + dir * 4.5, y: midY + 4))
        tick.lineWidth = 1.4
        tick.lineCapStyle = .round
        tick.lineJoinStyle = .round
        warningRed.setStroke()
        tick.stroke()
    }

    private func drawCabinBreezeWisps(in carRect: NSRect) {
        guard snapshot.isBreezeActive else { return }
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        let phase = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.5 : breezePhase
        let minX = carRect.minX
        let minY = carRect.minY
        let w = carRect.width
        let h = carRect.height

        struct WispStream {
            let xStart: CGFloat
            let xCtrl: CGFloat
            let xEnd: CGFloat
            let phaseBias: CGFloat
        }

        struct SeatPlume {
            let mistX: CGFloat
            let mistRadiusX: CGFloat
            let streams: [WispStream]
        }

        struct RowSpec {
            let yStart: CGFloat
            let yEnd: CGFloat
            let phaseOffset: CGFloat
            let plumes: [SeatPlume]
        }

        // 3 separate rows moving from vents toward seats, 2-3 fine fanning wisps per seat
        // Row 1: front dash vents (~y 0.235) -> Row 1 seats (~y 0.385)
        // Row 2: center/B-pillar vents (~y 0.455) -> Row 2 seats (~y 0.585)
        // Row 3: rear vents (~y 0.645) -> Row 3 seats (~y 0.745)
        let rowSpecs: [RowSpec] = [
            RowSpec(
                yStart: 0.235,
                yEnd: 0.385,
                phaseOffset: 0.00,
                plumes: [
                    SeatPlume(
                        mistX: 0.32,
                        mistRadiusX: 0.115,
                        streams: [
                            WispStream(xStart: 0.31, xCtrl: 0.26, xEnd: 0.23, phaseBias: 0.00),
                            WispStream(xStart: 0.33, xCtrl: 0.32, xEnd: 0.33, phaseBias: 0.14),
                            WispStream(xStart: 0.36, xCtrl: 0.40, xEnd: 0.43, phaseBias: 0.28)
                        ]
                    ),
                    SeatPlume(
                        mistX: 0.68,
                        mistRadiusX: 0.115,
                        streams: [
                            WispStream(xStart: 0.64, xCtrl: 0.60, xEnd: 0.57, phaseBias: 0.08),
                            WispStream(xStart: 0.67, xCtrl: 0.68, xEnd: 0.67, phaseBias: 0.22),
                            WispStream(xStart: 0.69, xCtrl: 0.74, xEnd: 0.77, phaseBias: 0.34)
                        ]
                    )
                ]
            ),
            RowSpec(
                yStart: 0.455,
                yEnd: 0.585,
                phaseOffset: 0.33,
                plumes: [
                    SeatPlume(
                        mistX: 0.32,
                        mistRadiusX: 0.115,
                        streams: [
                            WispStream(xStart: 0.30, xCtrl: 0.25, xEnd: 0.22, phaseBias: 0.04),
                            WispStream(xStart: 0.34, xCtrl: 0.33, xEnd: 0.33, phaseBias: 0.18),
                            WispStream(xStart: 0.39, xCtrl: 0.42, xEnd: 0.44, phaseBias: 0.30)
                        ]
                    ),
                    SeatPlume(
                        mistX: 0.68,
                        mistRadiusX: 0.115,
                        streams: [
                            WispStream(xStart: 0.61, xCtrl: 0.58, xEnd: 0.56, phaseBias: 0.10),
                            WispStream(xStart: 0.66, xCtrl: 0.67, xEnd: 0.67, phaseBias: 0.24),
                            WispStream(xStart: 0.70, xCtrl: 0.75, xEnd: 0.78, phaseBias: 0.36)
                        ]
                    )
                ]
            ),
            RowSpec(
                yStart: 0.645,
                yEnd: 0.745,
                phaseOffset: 0.66,
                plumes: [
                    SeatPlume(
                        mistX: 0.40,
                        mistRadiusX: 0.095,
                        streams: [
                            WispStream(xStart: 0.41, xCtrl: 0.36, xEnd: 0.33, phaseBias: 0.06),
                            WispStream(xStart: 0.44, xCtrl: 0.43, xEnd: 0.45, phaseBias: 0.24)
                        ]
                    ),
                    SeatPlume(
                        mistX: 0.60,
                        mistRadiusX: 0.095,
                        streams: [
                            WispStream(xStart: 0.56, xCtrl: 0.57, xEnd: 0.55, phaseBias: 0.12),
                            WispStream(xStart: 0.59, xCtrl: 0.64, xEnd: 0.67, phaseBias: 0.30)
                        ]
                    )
                ]
            )
        ]

        ctx.saveGState()

        // Keep volumetric mist and wisps softly clipped inside the cabin interior
        let cabinClipRect = CGRect(
            x: minX + w * 0.16,
            y: minY + h * 0.21,
            width: w * 0.68,
            height: h * 0.59
        )
        let cabinClipPath = CGPath(
            roundedRect: cabinClipRect,
            cornerWidth: w * 0.16,
            cornerHeight: h * 0.08,
            transform: nil
        )
        ctx.addPath(cabinClipPath)
        ctx.clip()

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for row in rowSpecs {
            let localPhase = (phase + row.phaseOffset).truncatingRemainder(dividingBy: 1.0)
            let fadeIn = min(1.0, localPhase / 0.22)
            let fadeOut = min(1.0, (1.0 - localPhase) / 0.25)
            let rowAlpha = max(0.36, min(0.86, fadeIn * fadeOut * 0.86))

            let span = row.yEnd - row.yStart
            let travel = (localPhase - 0.5) * span * 0.24
            let y1 = minY + h * (row.yStart + travel)
            let y2 = minY + h * (row.yEnd + travel)
            let ym = (y1 + y2) * 0.5

            for plume in row.plumes {
                // 1. Soft translucent diffuse warm coral red mist plume
                let mistCenterX = minX + w * plume.mistX
                let mistCenterY = ym + (y2 - y1) * 0.06
                let rx = w * plume.mistRadiusX
                let ry = (y2 - y1) * 0.68

                let mistColors = [
                    CGColor(colorSpace: colorSpace, components: [0.96, 0.27, 0.23, 0.24 * rowAlpha])!,
                    CGColor(colorSpace: colorSpace, components: [0.95, 0.31, 0.25, 0.11 * rowAlpha])!,
                    CGColor(colorSpace: colorSpace, components: [0.95, 0.31, 0.25, 0.0])!
                ] as CFArray
                let mistLocations: [CGFloat] = [0.0, 0.52, 1.0]

                if let gradient = CGGradient(colorsSpace: colorSpace, colors: mistColors, locations: mistLocations) {
                    ctx.saveGState()
                    ctx.translateBy(x: mistCenterX, y: mistCenterY)
                    ctx.scaleBy(x: 1.0, y: ry / max(rx, 1.0))
                    ctx.drawRadialGradient(
                        gradient,
                        startCenter: .zero,
                        startRadius: 0.0,
                        endCenter: .zero,
                        endRadius: rx,
                        options: [.drawsAfterEndLocation]
                    )
                    ctx.restoreGState()
                }

                // 2. Luminous thin tapering gently fanning curved flowing wisps (no arrows, no dots)
                let steps = 12
                for s in plume.streams {
                    let p0 = CGPoint(x: minX + w * s.xStart, y: y1)
                    let pc = CGPoint(x: minX + w * s.xCtrl, y: ym)
                    let p1 = CGPoint(x: minX + w * s.xEnd, y: y2)

                    let streamPhase = (localPhase + s.phaseBias).truncatingRemainder(dividingBy: 1.0)

                    for i in 0..<steps {
                        let t0 = CGFloat(i) / CGFloat(steps)
                        let t1 = CGFloat(i + 1) / CGFloat(steps)
                        let tm = (t0 + t1) * 0.5

                        // Smooth fade at both ends + gentle flowing shimmer along the stream
                        let endFade = pow(sin(tm * .pi), 0.85)
                        let flowWave = 0.72 + 0.28 * sin(((tm - streamPhase) * 2.0 * .pi) + (.pi * 0.5))
                        let strength = endFade * flowWave

                        let u0 = 1.0 - t0
                        let q0 = CGPoint(
                            x: u0 * u0 * p0.x + 2.0 * u0 * t0 * pc.x + t0 * t0 * p1.x,
                            y: u0 * u0 * p0.y + 2.0 * u0 * t0 * pc.y + t0 * t0 * p1.y
                        )
                        let u1 = 1.0 - t1
                        let q1 = CGPoint(
                            x: u1 * u1 * p0.x + 2.0 * u1 * t1 * pc.x + t1 * t1 * p1.x,
                            y: u1 * u1 * p0.y + 2.0 * u1 * t1 * pc.y + t1 * t1 * p1.y
                        )

                        // Soft warm coral glow halo (visible even on white seats)
                        ctx.setStrokeColor(red: 0.94, green: 0.24, blue: 0.20, alpha: rowAlpha * strength * 0.30)
                        ctx.setLineWidth(0.55 + 2.15 * endFade)
                        ctx.beginPath()
                        ctx.move(to: q0)
                        ctx.addLine(to: q1)
                        ctx.strokePath()

                        // Thin luminous tapering wisp core
                        ctx.setStrokeColor(red: 1.0, green: 0.46, blue: 0.38, alpha: rowAlpha * strength * 0.68)
                        ctx.setLineWidth(0.22 + 0.82 * endFade)
                        ctx.beginPath()
                        ctx.move(to: q0)
                        ctx.addLine(to: q1)
                        ctx.strokePath()
                    }
                }
            }
        }

        ctx.restoreGState()
    }

    private func drawSeatAndWheelOverlays(in carRect: NSRect) {
        // Steering wheel heat (measured center: 0.32, 0.31)
        let wheelCenter = NSPoint(
            x: carRect.minX + carRect.width * 0.32,
            y: carRect.minY + carRect.height * 0.31
        )
        let wheelActive = (snapshot.steeringWheelHeater == true) || ((snapshot.steeringWheelHeatLevel ?? 0) > 0)
        drawSteeringWheelIndicator(
            center: wheelCenter,
            active: wheelActive,
            level: snapshot.steeringWheelHeatLevel,
            hovered: hoveredTarget == .steeringWheel && !isCommandBusy
        )

        // Measured 6-seat centers: x = 0.33 / 0.67 for rows 1 & 2, 0.41 / 0.59 for rear; y = 0.40 / 0.60 / 0.76
        let seats: [(CGFloat, CGFloat, Int?, Int?, Bool?)] = [
            (0.33, 0.40, snapshot.seatHeaterLeft, snapshot.seatFanFrontLeft, snapshot.autoSeatClimateLeft),
            (0.67, 0.40, snapshot.seatHeaterRight, snapshot.seatFanFrontRight, snapshot.autoSeatClimateRight),
            (0.33, 0.60, snapshot.seatHeaterRearLeft, snapshot.seatFanSecondRowLeft, nil),
            (0.67, 0.60, snapshot.seatHeaterRearRight, snapshot.seatFanSecondRowRight, nil),
            (0.41, 0.76, snapshot.seatHeaterThirdRowLeft, nil, nil),
            (0.59, 0.76, snapshot.seatHeaterThirdRowRight, nil, nil)
        ]

        for (idx, seat) in seats.enumerated() {
            let (rx, ry, heat, fan, autoFlag) = seat
            let isHovered = hoveredTarget == .seat(idx) && !isCommandBusy
            let pendingPhase = (pendingSeatCycle?.seatIndex == idx) ? pendingSeatCycle?.currentPhase : nil
            let isSelected = pendingPhase != nil
            if isSelected || isHovered {
                let cushionRect = seatHitRect(index: idx, in: carRect)
                let outline = NSBezierPath(roundedRect: cushionRect, xRadius: 8, yRadius: 8)
                if isSelected {
                    coolBlue.withAlphaComponent(0.75).setStroke()
                    outline.lineWidth = 1.5
                } else {
                    (isDarkMode ? NSColor.white : charcoal).withAlphaComponent(0.45).setStroke()
                    outline.lineWidth = 1.1
                }
                outline.stroke()
            }
            let pt = NSPoint(x: carRect.minX + carRect.width * rx, y: carRect.minY + carRect.height * ry)
            drawSeatBadge(
                center: pt,
                heatLevel: heat,
                fanLevel: fan,
                isAuto: autoFlag == true,
                pendingPhase: pendingPhase,
                hovered: isHovered,
                selected: isSelected
            )
        }
    }

    private func drawSteeringWheelIndicator(center: NSPoint, active: Bool, level: Int?, hovered: Bool) {
        let r: CGFloat = 6.5
        let bgRect = NSRect(x: center.x - r - 2, y: center.y - r - 2, width: (r + 2) * 2, height: (r + 2) * 2)
        NSColor(calibratedWhite: 0.08, alpha: hovered ? 0.78 : 0.55).setFill()
        let bgPath = NSBezierPath(ovalIn: bgRect)
        bgPath.fill()

        if hovered {
            NSColor.white.withAlphaComponent(0.85).setStroke()
            bgPath.lineWidth = 1.4
            bgPath.stroke()
        }

        let ringRect = NSRect(x: center.x - r + 1, y: center.y - r + 1, width: (r - 1) * 2, height: (r - 1) * 2)
        let ring = NSBezierPath(ovalIn: ringRect)
        ring.lineWidth = 1.5
        (active ? heatOrange : NSColor(calibratedWhite: 0.72, alpha: hovered ? 0.90 : 0.55)).setStroke()
        ring.stroke()

        let hub = NSBezierPath(ovalIn: NSRect(x: center.x - 1.5, y: center.y - 1.5, width: 3, height: 3))
        (active ? heatOrange : NSColor(calibratedWhite: 0.72, alpha: hovered ? 0.90 : 0.55)).setFill()
        hub.fill()
    }

    private func drawSeatBadge(center: NSPoint, heatLevel: Int?, fanLevel: Int?, isAuto: Bool, pendingPhase: SeatCyclePhase? = nil, hovered: Bool, selected: Bool = false) {
        let pillW: CGFloat = (pendingPhase == nil && isAuto) ? 24 : 20
        let pillH: CGFloat = 15
        let rect = NSRect(x: center.x - pillW / 2, y: center.y - pillH / 2, width: pillW, height: pillH)
        let pill = NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5)

        if let pending = pendingPhase {
            switch pending {
            case .automaticBeforeHeat, .automaticBeforeCool:
                NSColor(calibratedWhite: 0.12, alpha: hovered ? 0.85 : 0.72).setFill()
                pill.fill()
                drawCenteredBadgeText("A", in: rect, color: NSColor(calibratedWhite: 0.92, alpha: 0.95))
            case .heat(let level):
                heatOrange.withAlphaComponent(hovered ? 1.0 : 0.94).setFill()
                pill.fill()
                drawCenteredBadgeText("\(level)", in: rect, color: .white)
            case .cool(let level):
                coolBlue.withAlphaComponent(hovered ? 1.0 : 0.94).setFill()
                pill.fill()
                drawCenteredBadgeText("\(level)", in: rect, color: .white)
            case .offBeforeHeat, .offBeforeCool:
                NSColor(calibratedWhite: 0.14, alpha: hovered ? 0.85 : 0.72).setFill()
                pill.fill()
                drawCenteredBadgeText("끔", in: rect, color: NSColor(calibratedWhite: 0.88, alpha: 0.92))
            }
        } else {
            let heat = heatLevel ?? 0
            let fan = fanLevel ?? 0

            if heat > 0 {
                heatOrange.withAlphaComponent(hovered ? 1.0 : 0.92).setFill()
                pill.fill()
                let label = isAuto ? "A\(heat)" : "\(heat)"
                drawCenteredBadgeText(label, in: rect, color: .white)
            } else if fan > 0 {
                coolBlue.withAlphaComponent(hovered ? 1.0 : 0.92).setFill()
                pill.fill()
                let label = isAuto ? "A\(fan)" : "F\(fan)"
                drawCenteredBadgeText(label, in: rect, color: .white)
            } else if heatLevel == nil && fanLevel == nil && !isAuto {
                // Unknown state: distinct muted pill with dash
                NSColor(calibratedWhite: 0.14, alpha: hovered ? 0.70 : 0.40).setFill()
                pill.fill()
                drawCenteredBadgeText("—", in: rect, color: NSColor(calibratedWhite: 0.68, alpha: hovered ? 0.95 : 0.75))
            } else {
                NSColor(calibratedWhite: 0.12, alpha: hovered ? 0.78 : 0.55).setFill()
                pill.fill()
                if isAuto {
                    drawCenteredBadgeText("A", in: rect, color: NSColor(calibratedWhite: 0.85, alpha: 0.85))
                } else {
                    // Idle gray seat heater wave lines when heat is explicitly zero
                    let waveColor = NSColor(calibratedWhite: 0.78, alpha: hovered ? 0.90 : 0.58)
                    waveColor.setStroke()
                    for offset in [-3.5, 0.0, 3.5] as [CGFloat] {
                        let wp = NSBezierPath()
                        wp.move(to: NSPoint(x: center.x + offset, y: center.y + 3.2))
                        wp.curve(
                            to: NSPoint(x: center.x + offset, y: center.y - 3.2),
                            controlPoint1: NSPoint(x: center.x + offset - 1.3, y: center.y + 1.0),
                            controlPoint2: NSPoint(x: center.x + offset + 1.3, y: center.y - 1.0)
                        )
                        wp.lineWidth = 1.15
                        wp.lineCapStyle = .round
                        wp.stroke()
                    }
                }
            }
        }

        if selected {
            coolBlue.withAlphaComponent(0.95).setStroke()
            pill.lineWidth = 1.6
            pill.stroke()
        } else if hovered {
            NSColor.white.withAlphaComponent(0.88).setStroke()
            pill.lineWidth = 1.3
            pill.stroke()
        }
    }

    private func drawCenteredBadgeText(_ text: String, in rect: NSRect, color: NSColor) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .bold),
            .foregroundColor: color
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let pt = NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2 - 0.5)
        (text as NSString).draw(at: pt, withAttributes: attrs)
    }

    private func drawChargingPortAndCaption(in carRect: NSRect, leftMarginX: CGFloat) {
        // Car left visible boundary at rear port is carRect.minX + 12 (x=166pt at 456pt logical width)
        let portPt = NSPoint(x: carRect.minX + 12.0, y: carRect.minY + carRect.height * 0.85)
        let isDoorOpen = snapshot.chargePortDoorOpen == true
        let latch = snapshot.chargePortLatch?.lowercased()
        let latchEngaged = latch == "engaged"
        let hasCable = latchEngaged || snapshot.isCharging

        if isDoorOpen || hasCable {
            let accentColor: NSColor = hasCable ? calmTeal : heatOrange

            // Physically swung-out charge port flap above socket (approx 16x8 pt)
            if isDoorOpen {
                let flap = NSBezierPath()
                flap.move(to: NSPoint(x: portPt.x + 0.5, y: portPt.y - 12.0))
                flap.line(to: NSPoint(x: portPt.x - 13.5, y: portPt.y - 14.5))
                flap.curve(
                    to: NSPoint(x: portPt.x - 15.5, y: portPt.y - 12.5),
                    controlPoint1: NSPoint(x: portPt.x - 15.2, y: portPt.y - 14.7),
                    controlPoint2: NSPoint(x: portPt.x - 15.7, y: portPt.y - 13.8)
                )
                flap.line(to: NSPoint(x: portPt.x - 14.5, y: portPt.y - 8.2))
                flap.curve(
                    to: NSPoint(x: portPt.x - 12.5, y: portPt.y - 6.8),
                    controlPoint1: NSPoint(x: portPt.x - 14.3, y: portPt.y - 7.2),
                    controlPoint2: NSPoint(x: portPt.x - 13.5, y: portPt.y - 6.7)
                )
                flap.line(to: NSPoint(x: portPt.x + 0.5, y: portPt.y - 5.5))
                flap.close()

                if let graphite = NSGradient(colors: [
                    NSColor(calibratedWhite: 0.32, alpha: 0.98),
                    NSColor(calibratedWhite: 0.16, alpha: 0.98)
                ]) {
                    graphite.draw(in: flap, angle: 115)
                } else {
                    NSColor(calibratedWhite: 0.22, alpha: 0.98).setFill()
                    flap.fill()
                }

                // Subtle dark border for physical definition
                NSColor(calibratedWhite: 0.08, alpha: 0.85).setStroke()
                flap.lineWidth = 0.8
                flap.stroke()

                // Highlight rim along the outer swung-out edge
                let rim = NSBezierPath()
                rim.move(to: NSPoint(x: portPt.x - 0.5, y: portPt.y - 12.0))
                rim.line(to: NSPoint(x: portPt.x - 13.5, y: portPt.y - 14.5))
                rim.curve(
                    to: NSPoint(x: portPt.x - 15.5, y: portPt.y - 12.5),
                    controlPoint1: NSPoint(x: portPt.x - 15.2, y: portPt.y - 14.7),
                    controlPoint2: NSPoint(x: portPt.x - 15.7, y: portPt.y - 13.8)
                )
                rim.line(to: NSPoint(x: portPt.x - 14.5, y: portPt.y - 8.2))
                rim.lineWidth = 1.25
                rim.lineCapStyle = .round
                rim.lineJoinStyle = .round
                accentColor.withAlphaComponent(0.92).setStroke()
                rim.stroke()

                // Small hinge pin anchored to body edge
                let hingeRect = NSRect(x: portPt.x - 1.5, y: portPt.y - 10.5, width: 3.0, height: 3.5)
                NSColor(calibratedWhite: 0.45, alpha: 0.95).setFill()
                NSBezierPath(roundedRect: hingeRect, xRadius: 1.0, yRadius: 1.0).fill()
            }

            // Visible circular socket touching car body boundary
            let socketCenter = NSPoint(x: portPt.x - 1.5, y: portPt.y)
            let socketRadius: CGFloat = 4.0
            let socketRect = NSRect(
                x: socketCenter.x - socketRadius,
                y: socketCenter.y - socketRadius,
                width: socketRadius * 2.0,
                height: socketRadius * 2.0
            )
            let socketPath = NSBezierPath(ovalIn: socketRect)
            NSColor(calibratedWhite: 0.14, alpha: 0.96).setFill()
            socketPath.fill()
            accentColor.setStroke()
            socketPath.lineWidth = 1.35
            socketPath.stroke()

            if !hasCable {
                // Inner dark pin core so open socket is clearly legible
                let innerRect = NSRect(
                    x: socketCenter.x - 1.6,
                    y: socketCenter.y - 1.6,
                    width: 3.2,
                    height: 3.2
                )
                accentColor.withAlphaComponent(0.75).setFill()
                NSBezierPath(ovalIn: innerRect).fill()
            } else {
                // Plug & cable attached directly to the circular socket, unobstructed
                let plugRect = NSRect(x: socketCenter.x - 9.5, y: socketCenter.y - 3.0, width: 7.5, height: 6.0)
                accentColor.setFill()
                NSBezierPath(roundedRect: plugRect, xRadius: 2.0, yRadius: 2.0).fill()

                let cable = NSBezierPath()
                cable.move(to: NSPoint(x: plugRect.minX, y: plugRect.midY))
                cable.curve(
                    to: NSPoint(x: plugRect.minX - 18.0, y: plugRect.midY + 18.0),
                    controlPoint1: NSPoint(x: plugRect.minX - 10.0, y: plugRect.midY + 1.0),
                    controlPoint2: NSPoint(x: plugRect.minX - 16.5, y: plugRect.midY + 9.0)
                )
                cable.lineWidth = 2.4
                cable.lineCapStyle = .round
                accentColor.setStroke()
                cable.stroke()
            }
        }

        // Adjacent lower-left gutter caption (always show "충전구 열림" when open, with "케이블 고정" beneath if engaged)
        var captionLines: [String] = []
        let captionColor: NSColor
        if isDoorOpen {
            captionLines.append("충전구 열림")
            if latchEngaged {
                captionLines.append("케이블 고정")
            } else if latch == "blocking" {
                captionLines.append("래치 걸림")
            }
            captionColor = hasCable ? calmTeal : heatOrange
        } else if latchEngaged {
            captionLines.append("케이블 고정")
            captionColor = calmTeal
        } else if latch == "blocking" {
            captionLines.append("래치 걸림")
            captionColor = warningRed
        } else if snapshot.isCharging {
            captionLines.append("충전 중")
            captionColor = calmTeal
        } else {
            captionColor = secondaryText
        }

        if !captionLines.isEmpty {
            let maxRight = portPt.x - (hasCable ? 36.0 : 24.0)
            let availW = max(56.0, maxRight - leftMarginX)
            let lineH: CGFloat = 14.0
            let totalH = CGFloat(captionLines.count) * lineH
            let startY = portPt.y - totalH / 2.0

            for (idx, line) in captionLines.enumerated() {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 11, weight: idx == 0 ? .semibold : .medium),
                    .foregroundColor: captionColor
                ]
                let lineY = startY + CGFloat(idx) * lineH
                let sz = (line as NSString).size(withAttributes: attrs)
                if sz.width <= availW {
                    drawRightAligned(line, rightX: maxRight, y: lineY, attributes: attrs)
                } else {
                    drawTruncatedText(line, in: NSRect(x: leftMarginX, y: lineY, width: availW, height: lineH), attributes: attrs)
                }
            }
        }
    }

    private func drawLeaderLine(from start: NSPoint, to end: NSPoint, isAlert: Bool) {
        let color = isAlert ? warningRed.withAlphaComponent(0.82) : leaderColor
        color.setStroke()
        color.setFill()

        let dot = NSBezierPath(ovalIn: NSRect(x: start.x - 2.2, y: start.y - 2.2, width: 4.4, height: 4.4))
        dot.fill()

        let path = NSBezierPath()
        path.move(to: start)
        let midX = start.x + (end.x - start.x) * 0.48
        path.line(to: NSPoint(x: midX, y: end.y))
        path.line(to: end)
        path.lineWidth = 1.0
        path.stroke()
    }

    // MARK: - Section 3: Center Climate Row & Winter Preset

    private func drawClimateRow(x: CGFloat, y: CGFloat, width: CGFloat) {
        let rowRect = climateRowRect()
        let alphaFactor: CGFloat = isInteractionDisabled ? 0.55 : 1.0

        let isOn = snapshot.isClimateOn == true
        let climateText: String
        let climateColor: NSColor
        if let on = snapshot.isClimateOn {
            climateText = on ? "공조 켜짐" : "공조 꺼짐"
            climateColor = (on ? warningRed : secondaryText).withAlphaComponent(alphaFactor)
        } else {
            climateText = "공조 미확인"
            climateColor = tertiaryText.withAlphaComponent(alphaFactor)
        }

        let inStr = formatTemp(snapshot.insideTemp)
        let outStr = formatTemp(snapshot.outsideTemp)
        let tempText = "실내 \(inStr)  ·  실외 \(outStr)"

        let climateAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: isOn ? .semibold : .medium),
            .foregroundColor: climateColor
        ]
        let tempAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular),
            .foregroundColor: secondaryText.withAlphaComponent(alphaFactor)
        ]

        let iconSize: CGFloat = 12
        let iconGap: CGFloat = 5
        let groupGap: CGFloat = 12
        let climateW = (climateText as NSString).size(withAttributes: climateAttrs).width
        let tempW = (tempText as NSString).size(withAttributes: tempAttrs).width
        let totalW = min(rowRect.width, iconSize + iconGap + climateW + groupGap + tempW)
        let startX = rowRect.minX + max(0, (rowRect.width - totalW) / 2.0)
        let textY = rowRect.minY + 2

        drawSymbol(
            named: "fan.fill",
            in: NSRect(x: startX, y: textY + 2, width: iconSize, height: iconSize),
            color: (isOn ? warningRed : secondaryText).withAlphaComponent(alphaFactor)
        )
        (climateText as NSString).draw(at: NSPoint(x: startX + iconSize + iconGap, y: textY), withAttributes: climateAttrs)
        let tempX = startX + iconSize + iconGap + climateW + groupGap
        let maxTempW = max(40, rowRect.maxX - tempX)
        drawTruncatedText(tempText, in: NSRect(x: tempX, y: textY, width: maxTempW, height: 16), attributes: tempAttrs)
    }

    private func drawClimatePowerButton(alphaFactor: CGFloat) {
        let powerRect = climatePowerButtonRect()
        let isOn = snapshot.isClimateOn == true
        let isPowerHovered = (hoveredTarget == .climatePowerButton) && !isInteractionDisabled
        let isPowerPressed = (pressedTarget == .climatePowerButton) && !isInteractionDisabled
        let powerPath = NSBezierPath(roundedRect: powerRect, xRadius: 6, yRadius: 6)
        let powerFill: NSColor = {
            if isPowerPressed {
                return isDarkMode ? NSColor(calibratedWhite: 1.0, alpha: 0.18) : NSColor(calibratedWhite: 0.0, alpha: 0.12)
            }
            if isPowerHovered {
                return isDarkMode ? NSColor(calibratedWhite: 1.0, alpha: 0.13) : NSColor(calibratedWhite: 0.0, alpha: 0.08)
            }
            return isDarkMode ? NSColor(calibratedWhite: 1.0, alpha: 0.07) : NSColor(calibratedWhite: 0.0, alpha: 0.045)
        }()
        powerFill.withAlphaComponent(powerFill.alphaComponent * alphaFactor).setFill()
        powerPath.fill()

        let powerStroke = (isOn ? warningRed : borderColor).withAlphaComponent((isPowerHovered ? 0.55 : 0.30) * alphaFactor)
        powerStroke.setStroke()
        powerPath.lineWidth = 0.8
        powerPath.stroke()

        let powerTitle = isOn ? "공조 끄기" : "공조 켜기"
        let powerAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: (isOn ? warningRed : charcoal).withAlphaComponent(alphaFactor)
        ]
        let pSize = (powerTitle as NSString).size(withAttributes: powerAttrs)
        (powerTitle as NSString).draw(
            at: NSPoint(x: powerRect.midX - pSize.width / 2.0, y: powerRect.midY - pSize.height / 2.0 - 0.5),
            withAttributes: powerAttrs
        )
    }

    private func drawTempSliderRow() {
        let row = tempSliderRowRect()
        let track = tempSliderTrackRect()
        let alphaFactor: CGFloat = isInteractionDisabled ? 0.50 : 1.0
        let isHovered = (hoveredTarget == .tempSlider || isDraggingTempSlider) && !isInteractionDisabled

        let displayTemp: Int? = isDraggingTempSlider ? sliderDragTemp : currentDriverTempInt()
        let tempLabel = displayTemp.map { "\($0)°" } ?? "—°"

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: secondaryText.withAlphaComponent(alphaFactor)
        ]
        ("희망" as NSString).draw(at: NSPoint(x: row.minX, y: row.minY + 4), withAttributes: titleAttrs)

        let valAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: (isDraggingTempSlider ? coolBlue : charcoal).withAlphaComponent(alphaFactor)
        ]
        (tempLabel as NSString).draw(at: NSPoint(x: row.minX + 28, y: row.minY + 3), withAttributes: valAttrs)

        let boundAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .regular),
            .foregroundColor: tertiaryText.withAlphaComponent(alphaFactor)
        ]
        drawRightAligned("16°", rightX: track.minX - 7, y: row.minY + 5, attributes: boundAttrs)

        // Thin horizontal slider track
        let trackPath = NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2)
        barTrackColor.withAlphaComponent(barTrackColor.alphaComponent * alphaFactor).setFill()
        trackPath.fill()

        if let t = displayTemp {
            let ratio = CGFloat(t - 16) / 12.0
            let fillW = max(2, track.width * ratio)
            let fillRect = NSRect(x: track.minX, y: track.minY, width: fillW, height: track.height)
            let fillColor = (isDraggingTempSlider ? coolBlue : (snapshot.isClimateOn == true ? warningRed : secondaryText))
            fillColor.withAlphaComponent(0.85 * alphaFactor).setFill()
            NSBezierPath(roundedRect: fillRect, xRadius: 2, yRadius: 2).fill()

            let thumbR: CGFloat = isHovered ? 6.5 : 5.5
            let thumbX = track.minX + track.width * ratio
            let thumbRect = NSRect(x: thumbX - thumbR, y: track.midY - thumbR, width: thumbR * 2, height: thumbR * 2)
            let thumbPath = NSBezierPath(ovalIn: thumbRect)
            NSColor.white.withAlphaComponent(alphaFactor).setFill()
            thumbPath.fill()

            let thumbBorder = (isDraggingTempSlider ? coolBlue : (isDarkMode ? NSColor.white : NSColor.black))
            thumbBorder.withAlphaComponent((isHovered ? 0.55 : 0.25) * alphaFactor).setStroke()
            thumbPath.lineWidth = 1.0
            thumbPath.stroke()
        }

        ("28°" as NSString).draw(at: NSPoint(x: track.maxX + 7, y: row.minY + 5), withAttributes: boundAttrs)
        drawClimatePowerButton(alphaFactor: isInteractionDisabled ? 0.55 : 1.0)
    }

    private func drawSeatPreviewLabel(beside winterRect: NSRect, rightEdge: CGFloat) {
        let targetIdx: Int?
        let phase: SeatCyclePhase
        let isPending: Bool
        if let cycle = pendingSeatCycle {
            targetIdx = cycle.seatIndex
            phase = cycle.currentPhase
            isPending = true
        } else if case .seat(let idx) = hoveredTarget {
            targetIdx = idx
            phase = currentSeededPhase(for: idx)
            isPending = false
        } else {
            return
        }
        guard let idx = targetIdx, idx >= 0, idx < Self.seatSpecs.count else { return }

        let seatName = Self.seatSpecs[idx].name
        let phaseText = seatPhaseKoreanLabel(phase)
        let label = isPending ? "\(seatName) · \(phaseText)" : "\(seatName) · \(phaseText)"

        let accent: NSColor = {
            switch phase {
            case .heat: return heatOrange
            case .cool: return coolBlue
            case .automaticBeforeHeat, .automaticBeforeCool: return calmTeal
            case .offBeforeHeat, .offBeforeCool: return secondaryText
            }
        }()

        let startX = winterRect.maxX + 10
        let availW = max(40, rightEdge - startX)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: isPending ? .semibold : .medium),
            .foregroundColor: accent.withAlphaComponent(isCommandBusy ? 0.50 : 0.95)
        ]
        drawTruncatedText(label, in: NSRect(x: startX, y: winterRect.minY + 6, width: availW, height: 16), attributes: attrs)
    }

    private func drawWinterButton(rect: NSRect) {
        let isHovered = (hoveredTarget == .winterButton) && !isInteractionDisabled
        let isPressed = (pressedTarget == .winterButton) && !isInteractionDisabled
        let alphaFactor: CGFloat = isInteractionDisabled ? 0.50 : 1.0

        let path = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)

        // Restrained blue tint + hairline contrast
        let fillColor: NSColor
        if isDarkMode {
            if isPressed {
                fillColor = NSColor(calibratedRed: 0.20, green: 0.34, blue: 0.48, alpha: 0.55)
            } else if isHovered {
                fillColor = NSColor(calibratedRed: 0.22, green: 0.36, blue: 0.52, alpha: 0.42)
            } else {
                fillColor = NSColor(calibratedRed: 0.18, green: 0.28, blue: 0.40, alpha: 0.30)
            }
        } else {
            if isPressed {
                fillColor = NSColor(calibratedRed: 0.80, green: 0.89, blue: 0.98, alpha: 0.90)
            } else if isHovered {
                fillColor = NSColor(calibratedRed: 0.86, green: 0.93, blue: 1.00, alpha: 0.92)
            } else {
                fillColor = NSColor(calibratedRed: 0.91, green: 0.95, blue: 1.00, alpha: 0.82)
            }
        }

        fillColor.withAlphaComponent(fillColor.alphaComponent * alphaFactor).setFill()
        path.fill()

        let strokeColor: NSColor = isDarkMode
            ? coolBlue.withAlphaComponent((isHovered ? 0.50 : 0.28) * alphaFactor)
            : coolBlue.withAlphaComponent((isHovered ? 0.42 : 0.24) * alphaFactor)
        strokeColor.setStroke()
        path.lineWidth = 0.85
        path.stroke()

        // Fine snowflake symbol + "겨울 준비" title inside ~94x26 button
        let iconSize: CGFloat = 11.5
        let titleText = "겨울 준비"
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .semibold),
            .foregroundColor: charcoal.withAlphaComponent(alphaFactor)
        ]
        let titleSize = (titleText as NSString).size(withAttributes: titleAttrs)
        let gap: CGFloat = 5
        let contentW = iconSize + gap + titleSize.width
        let startX = rect.midX - contentW / 2.0

        drawSymbol(
            named: "snowflake",
            in: NSRect(x: startX, y: rect.midY - iconSize / 2.0, width: iconSize, height: iconSize),
            color: coolBlue.withAlphaComponent(alphaFactor)
        )
        (titleText as NSString).draw(
            at: NSPoint(x: startX + iconSize + gap, y: rect.midY - titleSize.height / 2.0 - 0.5),
            withAttributes: titleAttrs
        )

        // Secondary text beside the button, outside its hit rect (no lightning)
        if pendingSeatCycle != nil { return }
        if case .seat = hoveredTarget { return }
        let detailText = "22° · 1·2열 열선 2단 · 핸들 열선"
        let detailAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .regular),
            .foregroundColor: secondaryText.withAlphaComponent(alphaFactor)
        ]
        let detailX = rect.maxX + 10
        let availDetailW = max(40, (Self.logicalWidth - 22) - detailX)
        let detailSize = (detailText as NSString).size(withAttributes: detailAttrs)
        let detailY = rect.midY - detailSize.height / 2.0
        drawTruncatedText(
            detailText,
            in: NSRect(x: detailX, y: detailY, width: availDetailW, height: detailSize.height),
            attributes: detailAttrs
        )
    }

    private func drawCommandStatus(x: CGFloat, y: CGFloat, width: CGFloat) {
        guard let msg = commandStatusMessage else { return }
        let color = isCommandBusy ? coolBlue : emerald
        let symbolName = isCommandBusy ? "arrow.triangle.2.circlepath" : "checkmark.circle.fill"
        let iconSize: CGFloat = 11

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: isCommandBusy ? secondaryText : charcoal
        ]
        let textW = min(width - iconSize - 6, (msg as NSString).size(withAttributes: attrs).width)
        let totalW = iconSize + 5 + textW
        let startX = x + max(0, (width - totalW) / 2.0)

        drawSymbol(
            named: symbolName,
            in: NSRect(x: startX, y: y + 2, width: iconSize, height: iconSize),
            color: color
        )
        drawTruncatedText(
            msg,
            in: NSRect(x: startX + iconSize + 5, y: y, width: width - iconSize - 5, height: 15),
            attributes: attrs
        )
    }

    // MARK: - Section 4: Lower Charge Area

    private func displayedChargeLimit() -> Int? {
        if let value = chargeDragValue { return value }
        if let value = chargePendingValue { return value }
        return snapshot.chargeLimitSOC
    }

    private func drawChargeSection(x: CGFloat, y: CGFloat, width: CGFloat) {
        var curY = y

        // Top row: Large thin % + status left, km right
        let levelStr = snapshot.batteryLevel.map { "\($0)%" } ?? "—%"
        let bigAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 38, weight: .thin),
            .foregroundColor: charcoal
        ]
        (levelStr as NSString).draw(at: NSPoint(x: x, y: curY - 5), withAttributes: bigAttrs)
        let bigW = (levelStr as NSString).size(withAttributes: bigAttrs).width

        let (stateLabel, stateColor) = localizedChargingState(snapshot.chargingState)
        let stateAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13.5, weight: .semibold),
            .foregroundColor: stateColor
        ]
        (stateLabel as NSString).draw(at: NSPoint(x: x + bigW + 10, y: curY + 15), withAttributes: stateAttrs)

        let rangeStr: String
        if let miles = snapshot.batteryRangeMiles {
            let km = Int((miles * Self.milesToKm).rounded())
            rangeStr = "\(km) km"
        } else {
            rangeStr = "— km"
        }
        let rangeAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 17, weight: .medium),
            .foregroundColor: charcoal
        ]
        drawRightAligned(rangeStr, rightX: x + width, y: curY + 12, attributes: rangeAttrs)

        curY += 46

        // Horizontal rounded mint green progress bar (0..100) with target tick
        let barH: CGFloat = 10
        let barRect = NSRect(x: x, y: curY, width: width, height: barH)
        barTrackColor.setFill()
        NSBezierPath(roundedRect: barRect, xRadius: barH / 2, yRadius: barH / 2).fill()

        if let level = snapshot.batteryLevel {
            let clamped = max(0, min(100, level))
            let fillW = max(barH, width * CGFloat(clamped) / 100.0)
            if clamped > 0 {
                let fillRect = NSRect(x: x, y: curY, width: min(width, fillW), height: barH)
                mint.setFill()
                NSBezierPath(roundedRect: fillRect, xRadius: barH / 2, yRadius: barH / 2).fill()
            }
        }

        let targetAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
            .foregroundColor: secondaryText
        ]

        if let limit = displayedChargeLimit() {
            let clamped = max(0, min(100, limit))
            let tickX = x + width * CGFloat(clamped) / 100.0
            let tickRect = NSRect(x: tickX - 1.0, y: curY - 3, width: 2.0, height: barH + 6)
            charcoal.withAlphaComponent(0.72).setFill()
            NSBezierPath(roundedRect: tickRect, xRadius: 1.0, yRadius: 1.0).fill()

            let targetText = "목표 \(clamped)%"
            let targetW = (targetText as NSString).size(withAttributes: targetAttrs).width
            let targetX = min(max(x, tickX - targetW / 2.0), x + width - targetW)
            (targetText as NSString).draw(at: NSPoint(x: targetX, y: curY + barH + 6), withAttributes: targetAttrs)
        } else {
            ("목표 —" as NSString).draw(at: NSPoint(x: x, y: curY + barH + 6), withAttributes: targetAttrs)
        }

        curY += barH + 28

        // Charging-only details (hidden when not charging)
        guard snapshot.isCharging else { return }

        // Row: clock icon + completion time + remaining time left, kW right
        let eta = formatETAParts()
        let clockSize: CGFloat = 12
        drawSymbol(
            named: "clock",
            in: NSRect(x: x, y: curY + 2, width: clockSize, height: clockSize),
            color: secondaryText
        )

        let etaTimeAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: charcoal
        ]
        let etaRemAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .regular),
            .foregroundColor: secondaryText
        ]
        let timeX = x + clockSize + 5
        (eta.time as NSString).draw(at: NSPoint(x: timeX, y: curY), withAttributes: etaTimeAttrs)
        if let rem = eta.remaining {
            let timeW = (eta.time as NSString).size(withAttributes: etaTimeAttrs).width
            (rem as NSString).draw(at: NSPoint(x: timeX + timeW + 8, y: curY + 0.5), withAttributes: etaRemAttrs)
        }

        let powerStr: String = snapshot.chargerPower.map { "\($0) kW" } ?? "— kW"
        let powerAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: charcoal
        ]
        drawRightAligned(powerStr, rightX: x + width, y: curY, attributes: powerAttrs)

        curY += 23
        drawHairline(x: x, y: curY, width: width)
        curY += 9

        // Row: 충전 12.8 kWh left, 남음 약 25.2 kWh right
        let addedStr: String = snapshot.chargeEnergyAdded.map { String(format: "충전 %.1f kWh", $0) } ?? "충전 —"
        let remKwhVal = formatRemainingKwh()
        let remKwhText = remKwhVal == "—" ? "남음 —" : "남음 \(remKwhVal)"

        let energyAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: charcoal
        ]
        (addedStr as NSString).draw(at: NSPoint(x: x, y: curY), withAttributes: energyAttrs)
        drawRightAligned(remKwhText, rightX: x + width, y: curY, attributes: energyAttrs)

        curY += 20

        // Discreet compact tertiary row: elapsed + electrical details (volts, amps, speed)
        var tertiaryParts: [String] = []
        if snapshot.started != nil {
            tertiaryParts.append("경과 \(formatElapsedText())")
        }
        let va = formatVoltageCurrent()
        if va != "—" {
            tertiaryParts.append(va)
        }
        if let rate = snapshot.chargeRateMilesPerHour {
            tertiaryParts.append(String(format: "%.0f km/h", rate * Self.milesToKm))
        }
        if !tertiaryParts.isEmpty {
            let tertiaryStr = tertiaryParts.joined(separator: " · ")
            let tertiaryAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular),
                .foregroundColor: tertiaryText
            ]
            drawTruncatedText(
                tertiaryStr,
                in: NSRect(x: x, y: curY, width: width, height: 15),
                attributes: tertiaryAttrs
            )
        }
    }

    // MARK: - Formatting Helpers

    private func isOpen(_ value: Int?) -> Bool {
        guard let v = value else { return false }
        return v > 0
    }

    private func formatTemp(_ value: Double?) -> String {
        guard let v = value else { return "—" }
        let rounded = Int(v.rounded())
        if rounded < 0 {
            return "−\(-rounded)°"
        }
        return "\(rounded)°"
    }

    private func localizedChargingState(_ raw: String?) -> (String, NSColor) {
        guard let state = raw else { return ("—", tertiaryText) }
        switch state.lowercased() {
        case "charging":
            return ("충전 중", emerald)
        case "starting":
            return ("충전 시작", emerald)
        case "complete":
            return ("충전 완료", emerald)
        case "stopped":
            return ("충전 중지", secondaryText)
        case "disconnected":
            return ("미연결", secondaryText)
        case "nopower":
            return ("전력 없음", warningRed)
        default:
            return (state, secondaryText)
        }
    }

    private func formatETAParts() -> (time: String, remaining: String?) {
        guard let mins = snapshot.minutesToFullCharge, mins >= 0 else {
            return ("—", nil)
        }
        let baseDate = snapshot.effectiveMeasuredDate ?? Date()
        let etaDate = baseDate.addingTimeInterval(Double(mins) * 60.0)
        let cal = Calendar.autoupdatingCurrent

        let tf = DateFormatter()
        tf.calendar = cal
        tf.dateFormat = "HH:mm"
        let hm = tf.string(from: etaDate)

        let dayPrefix: String
        if cal.isDate(etaDate, inSameDayAs: baseDate) {
            dayPrefix = hm
        } else if let tomorrow = cal.date(byAdding: .day, value: 1, to: baseDate),
                  cal.isDate(etaDate, inSameDayAs: tomorrow) {
            dayPrefix = "내일 \(hm)"
        } else {
            let df = DateFormatter()
            df.calendar = cal
            df.dateFormat = "M/d HH:mm"
            dayPrefix = df.string(from: etaDate)
        }

        let hours = mins / 60
        let remMins = mins % 60
        let remStr: String
        if hours > 0 && remMins > 0 {
            remStr = "\(hours)시간 \(remMins)분 남음"
        } else if hours > 0 {
            remStr = "\(hours)시간 남음"
        } else {
            remStr = "\(remMins)분 남음"
        }

        return (dayPrefix, remStr)
    }

    private func formatRemainingKwh() -> String {
        guard let added = snapshot.chargeEnergyAdded, added > 0,
              let milesAdded = snapshot.chargeMilesAddedRated, milesAdded > 0,
              let range = snapshot.batteryRangeMiles, range > 0,
              let level = snapshot.batteryLevel, level > 0,
              let target = snapshot.chargeLimitSOC, target > level else {
            return "—"
        }
        let est = (added / milesAdded) * range * Double(target - level) / Double(level)
        guard est.isFinite && est > 0 else { return "—" }
        return String(format: "약 %.1f kWh", est)
    }

    private func formatElapsedText() -> String {
        guard let started = snapshot.started else { return "기록 전" }
        let ref = snapshot.effectiveMeasuredDate ?? Date()
        let secs = max(0, Int(ref.timeIntervalSince(started)))
        let totalMins = secs / 60
        let hours = totalMins / 60
        let mins = totalMins % 60
        if hours > 0 {
            return "\(hours)시간 \(mins)분"
        }
        return "\(mins)분"
    }

    private func formatVoltageCurrent() -> String {
        let v = snapshot.chargerVoltage.map { "\($0)V" } ?? "—"
        let a = snapshot.chargerActualCurrent.map { "\($0)A" } ?? "—"
        if snapshot.chargerVoltage == nil && snapshot.chargerActualCurrent == nil {
            return "—"
        }
        return "\(v) · \(a)"
    }

    // MARK: - Drawing Primitives

    private func drawSymbol(named name: String, in rect: NSRect, color: NSColor) {
        let config = NSImage.SymbolConfiguration(pointSize: rect.height, weight: .medium)
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else {
            return
        }
        let tinted = NSImage(size: rect.size, flipped: false) { bounds in
            base.draw(in: bounds)
            color.set()
            bounds.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: nil)
    }

    private func drawRightAlignedWithSymbol(
        symbolName: String,
        text: String,
        rightX: CGFloat,
        y: CGFloat,
        symbolSize: CGFloat,
        symbolColor: NSColor,
        textAttributes: [NSAttributedString.Key: Any]
    ) {
        let textSize = (text as NSString).size(withAttributes: textAttributes)
        let textX = rightX - textSize.width
        (text as NSString).draw(at: NSPoint(x: textX, y: y), withAttributes: textAttributes)
        let iconRect = NSRect(
            x: textX - symbolSize - 4,
            y: y + max(0, (textSize.height - symbolSize) / 2.0),
            width: symbolSize,
            height: symbolSize
        )
        drawSymbol(named: symbolName, in: iconRect, color: symbolColor)
    }

    private func drawHairline(x: CGFloat, y: CGFloat, width: CGFloat) {
        dividerColor.setFill()
        NSBezierPath(rect: NSRect(x: x, y: y, width: width, height: 1.0)).fill()
    }

    private func drawRightAligned(_ text: String, rightX: CGFloat, y: CGFloat, attributes: [NSAttributedString.Key: Any]) {
        let size = (text as NSString).size(withAttributes: attributes)
        (text as NSString).draw(at: NSPoint(x: rightX - size.width, y: y), withAttributes: attributes)
    }

    private func drawTruncatedText(_ text: String, in rect: NSRect, attributes: [NSAttributedString.Key: Any]) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byClipping
        var merged = attributes
        merged[.paragraphStyle] = style

        let nsText = text as NSString
        let originalSize = nsText.size(withAttributes: merged)
        var finalSize = originalSize

        if originalSize.width > rect.width, rect.width > 0, let font = attributes[.font] as? NSFont {
            let minSize: CGFloat = 8.0
            let rawScaled = font.pointSize * (rect.width / originalSize.width)
            var currentSize = max(minSize, floor(rawScaled * 2.0) / 2.0)
            while currentSize >= minSize {
                let candidateFont = NSFont(descriptor: font.fontDescriptor, size: currentSize) ?? font
                merged[.font] = candidateFont
                finalSize = nsText.size(withAttributes: merged)
                if finalSize.width <= rect.width || currentSize <= minSize {
                    break
                }
                currentSize = max(minSize, currentSize - 0.5)
            }
        }

        let yOffset = max(0, (originalSize.height - finalSize.height) * 0.5)
        let drawRect = NSRect(x: rect.minX, y: rect.minY + yOffset, width: rect.width, height: max(rect.height, finalSize.height))
        nsText.draw(in: drawRect, withAttributes: merged)
    }
}
