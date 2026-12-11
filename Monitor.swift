import AppKit
import SwiftUI
import IOKit.ps

final class Monitor: ObservableObject {
    @Published var codex = [Meter]()
    @Published var gravity = [Meter]()
    @Published var battery = Meter.emptyMac
    @Published var cError: String?
    @Published var gError: String?
    @Published var cDate: Date?
    @Published var gDate: Date?
    @Published var now = Date()
    @Published var compact = UserDefaults.standard.bool(forKey:"compact") {
        didSet { UserDefaults.standard.set(compact, forKey:"compact") }
    }
    @Published var detail = false
    @Published var busy = false
    var resize: (() -> Void)?
    var showMenu: (() -> Void)?
    var onUpdate: (() -> Void)?
    private let feed = CodexFeed()
    private var timer: Timer?
    private var batterySource: CFRunLoopSource?
    private var pollingGravity = false
    private var lastC = Date.distantPast, lastG = Date.distantPast
    private var nextReset: Date?
    private var refreshingC = false
    private var lastBattery = Date.distantPast
    var mainCodex: Meter {
        codex.first(where: { $0.detail == "每周" }) ?? codex.first ?? Meter(id:"codex",name:"Codex",detail:"额度")
    }
    func meter(_ family:String, _ period:String) -> Meter {
        gravity.first(where:{ $0.name == family && $0.detail == period }) ??
            Meter(id:"ag-"+family+"-"+period,name:family,detail:period)
    }
    var meters: [Meter] { [battery, mainCodex, meter("Gemini","每周"), meter("Claude","每周")] }
    func secondary(_ m:Meter) -> Meter? {
        if m.id.hasPrefix("ag-") { return meter(m.name,"5 小时") }
        if m.name == "Codex" { return codex.first(where:{ $0.id != m.id }) }
        return nil
    }
    var details: [Meter] { codex + ["Gemini","Claude"].flatMap { [meter($0,"每周"),meter($0,"5 小时")] } }
    var waiting: Bool { cDate == nil && cError == nil || gDate == nil && gError == nil }
    var warning: Bool { cError != nil || gError != nil || details.contains { $0.expired(now) || $0.left == nil } }
    func issue(_ m: Meter) -> String? {
        if m.battery { return m.left == nil ? m.detail : nil }
        if m.expired(now) { return "等待重置确认" }
        if m.id.hasPrefix("ag-") { return gError ?? (gDate != nil && m.left == nil ? "该周期暂无读数" : nil) }
        return cError
    }
    func start() {
        signal(SIGPIPE, SIG_IGN)
        batterySource = IOPSNotificationCreateRunLoopSource({ ptr in
            guard let ptr else { return }
            Unmanaged<Monitor>.fromOpaque(ptr).takeUnretainedValue().readBattery()
        }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let batterySource { CFRunLoopAddSource(CFRunLoopGetMain(),batterySource,.commonModes) }
        feed.receive = { [weak self] rows, error in
            guard let self else { return }
            self.refreshingC = false
            self.cError = error
            if error == nil { self.codex = rows; self.cDate = Date() }
            self.changed()
        }
        refresh()
        let t = Timer(timeInterval:1,repeats:true) { [weak self] _ in self?.tick() }
        t.tolerance = 0.2
        RunLoop.main.add(t,forMode:.common); timer = t
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake),name:NSWorkspace.didWakeNotification,object:nil)
    }
    @objc func wake() {
        DispatchQueue.main.asyncAfter(deadline:.now()+1) { [weak self] in self?.refresh() }
    }
    private func readBattery() {
        let value = Readings.battery()
        if battery != value { battery = value }
        lastBattery = Date()
    }
    private func tick() {
        let current = Date()
        if detail || current.timeIntervalSince(now) >= 5 { now = current }
        if current.timeIntervalSince(lastBattery) >= 30 { readBattery() }
        if let nextReset, current >= nextReset { refresh(); return }
        if current.timeIntervalSince(lastC) >= (cError == nil ? 30 : 60) { refreshC() }
        if current.timeIntervalSince(lastG) >= 15 { refreshG() }
    }
    func refresh() {
        now = Date()
        nextReset = nil
        readBattery(); refreshC(); refreshG()
    }
    private func refreshC() {
        guard !refreshingC else { return }
        refreshingC = true; lastC = Date()
        feed.refresh()
    }
    private func refreshG() {
        guard !pollingGravity else { return }
        pollingGravity = true; lastG = Date()
        Task { @MainActor [weak self] in
            let (meters, error) = await GravityFeed.query()
            guard let self else { return }
            self.pollingGravity = false
            self.gError = error
            if error == nil { self.gravity = meters; self.gDate = Date() }
            self.changed()
        }
    }
    private func changed() {
        now = Date()
        nextReset = (codex + gravity).compactMap(\.reset).filter { $0 > now }.min()
        if !refreshingC && !pollingGravity { busy = false }
        onUpdate?()
    }
    func manuallyRefresh() { busy = true; refresh() }
    func stop() {
        timer?.invalidate(); feed.stop()
        if let batterySource { CFRunLoopSourceInvalidate(batterySource) }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
    func toggleDetail() { detail.toggle(); resize?() }
    func toggleCompact() { compact.toggle(); detail = false; resize?() }
    var width: CGFloat { compact && !detail ? 334 : 412 }
    var height: CGFloat { (compact && !detail ? 140 : 260) + (detail ? 266 : 0) }
}
