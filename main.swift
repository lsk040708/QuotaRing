import AppKit
import SwiftUI

final class FloatingWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
final class Hosting: NSHostingView<PanelView> {
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
}
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let monitor = Monitor()
    private var panel: FloatingWindow!
    private var status: NSStatusItem!
    private var host: Hosting!
    private let prefs = UserDefaults.standard
    private var isPreview = false
    private var onTop: Bool { !prefs.bool(forKey:"normalLevel") }
    private var previewWritten = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        isPreview = CommandLine.arguments.contains("--preview")
        if !isPreview {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier:"io.github.lsk040708.QuotaRing")
            if let existing = others.first(where: {$0.processIdentifier != getpid()}) {
                DistributedNotificationCenter.default().postNotificationName(.init("io.github.lsk040708.QuotaRing.reveal"),object:nil,userInfo:nil,deliverImmediately:true)
                _ = existing
                NSApp.terminate(nil); return
            }
            DistributedNotificationCenter.default().addObserver(self,selector:#selector(reveal),name:.init("io.github.lsk040708.QuotaRing.reveal"),object:nil)
            status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
            status.button?.image = NSImage(systemSymbolName:"circle.dotted.circle",accessibilityDescription:"余量环") ?? NSImage(systemSymbolName:"chart.pie",accessibilityDescription:"余量环")
            status.button?.toolTip = "余量环 · 显示、隐藏或刷新"
        }
        panel = FloatingWindow(contentRect:NSRect(x:0,y:0,width:monitor.width,height:monitor.height),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false; panel.hidesOnDeactivate = false
        panel.isFloatingPanel = true; panel.level = onTop ? .floating : .normal
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.animationBehavior = .none
        host = Hosting(rootView:PanelView(model:monitor))
        host.sizingOptions = []
        panel.contentView = host
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1200,height:760)
        let origin = prefs.string(forKey:"topLeft").map(NSPointFromString) ?? NSPoint(x:screen.maxX-monitor.width-22,y:screen.maxY-22)
        panel.setFrameTopLeftPoint(origin)
        panel.delegate = self
        resize()
        monitor.resize = { [weak self] in self?.resize(); self?.updateMenu() }
        monitor.showMenu = { [weak self] in self?.showMenu() }
        if !isPreview {
            NSEvent.addLocalMonitorForEvents(matching:.rightMouseDown) { [weak self] event in
                guard let self, event.window === self.panel else { return event }
                self.showMenu(); return nil
            }
            NotificationCenter.default.addObserver(self,selector:#selector(resize),name:NSApplication.didChangeScreenParametersNotification,object:nil)
            reveal()
        } else {
            monitor.onUpdate = { [weak self] in self?.previewIfReady() }
            DispatchQueue.main.asyncAfter(deadline:.now()+28) { [weak self] in self?.previewIfReady(force:true) }
        }
        if isPreview && CommandLine.arguments.contains("--sample") {
            let time = Calendar.current.startOfDay(for:Date()).addingTimeInterval(36000)
            monitor.now = time
            monitor.cDate = time
            monitor.gDate = time
            monitor.battery = Meter(id:"mac",name:"Mac",left:86,detail:"充电中",plugged:true,charging:true)
            monitor.codex = [Meter(id:"codex-primary",name:"Codex",left:72,reset:time.addingTimeInterval(172800),detail:"每周")]
            let week = time.addingTimeInterval(273600)
            let short = time.addingTimeInterval(10800)
            monitor.gravity = [
                Meter(id:"ag-g-weekly",name:"Gemini",left:64,reset:week,detail:"每周"),
                Meter(id:"ag-g-5h",name:"Gemini",left:88,reset:short,detail:"5 小时"),
                Meter(id:"ag-c-weekly",name:"Claude",left:91,reset:week,detail:"每周"),
                Meter(id:"ag-c-5h",name:"Claude",left:96,reset:short,detail:"5 小时")
            ]
            previewIfReady(force:true)
        } else { monitor.start() }
    }
    func windowDidMove(_ notification: Notification) {
        guard !isPreview, let panel else { return }
        prefs.set(NSStringFromPoint(NSPoint(x:panel.frame.minX,y:panel.frame.maxY)),forKey:"topLeft")
    }
    @objc func resize() {
        let current = panel.frame
        let area = (panel.screen ?? NSScreen.main)?.visibleFrame ?? current
        let x = min(max(area.minX,current.minX),area.maxX-monitor.width)
        let y = min(max(area.minY,current.maxY-monitor.height),area.maxY-monitor.height)
        panel.setFrame(NSRect(x:x,y:y,width:monitor.width,height:monitor.height),display:true)
        panel.invalidateShadow()
    }
    @objc func reveal() { resize(); panel.orderFrontRegardless(); updateMenu() }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool { reveal(); return true }
    @objc func toggleVisible() {
        if panel.isVisible { panel.orderOut(nil); updateMenu() } else { reveal() }
    }
    @objc func toggleCompact() { monitor.toggleCompact(); reveal() }
    @objc func toggleDetail() { monitor.toggleDetail(); reveal() }
    @objc func toggleTop() {
        prefs.set(onTop,forKey:"normalLevel"); panel.level = onTop ? .floating : .normal
        updateMenu()
    }
    @objc func refresh() { monitor.manuallyRefresh() }
    @objc func closeApp() { NSApp.terminate(nil) }
    func menu() -> NSMenu {
        let menu = NSMenu()
        func add(_ title:String,_ selector:Selector,_ key:String = "",check:Bool = false) {
            let item = menu.addItem(withTitle:title,action:selector,keyEquivalent:key)
            item.target = self; item.state = check ? .on : .off
        }
        add(panel.isVisible ? "隐藏悬浮窗" : "显示悬浮窗",#selector(toggleVisible))
        add("立即刷新",#selector(refresh),"r")
        add(monitor.detail ? "收起明细" : "查看额度明细",#selector(toggleDetail))
        menu.addItem(.separator())
        add("精简模式",#selector(toggleCompact),check:monitor.compact)
        add("保持置顶",#selector(toggleTop),check:onTop)
        menu.addItem(.separator())
        add("退出余量环",#selector(closeApp),"q")
        return menu
    }
    func showMenu() { menu().popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil) }
    func updateMenu() { status?.menu = menu() }
    func applicationWillTerminate(_ notification:Notification) { monitor.stop() }

    private func previewIfReady(force:Bool = false) {
        guard !previewWritten, force || (!monitor.waiting && monitor.cDate != nil && monitor.gDate != nil) else { return }
        previewWritten = true
        let previous = monitor.compact
        func capture(_ index:Int) {
            let names = ["标准","明细","精简"]
            if index == names.count {
                monitor.compact = previous
                NSApp.terminate(nil);return
            }
            monitor.compact = index == 2; monitor.detail = index == 1
            resize()
            DispatchQueue.main.asyncAfter(deadline:.now()+0.45) { [self] in
                host.layoutSubtreeIfNeeded()
                let bounds = host.bounds
                if let bitmap = host.bitmapImageRepForCachingDisplay(in:bounds) {
                    host.cacheDisplay(in:bounds,to:bitmap)
                    let url = URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent(names[index]+".png")
                    try? bitmap.representation(using:.png,properties:[:])?.write(to:url)
                }
                capture(index+1)
            }
        }
        capture(0)
    }
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
