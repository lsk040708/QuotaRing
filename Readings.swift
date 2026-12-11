import Foundation
import IOKit.ps
import Darwin

typealias JSON = [String: Any]
struct Meter: Equatable, Identifiable {
    var id: String
    var name: String
    var left: Double?
    var reset: Date?
    var detail: String
    var models: [String] = []
    var plugged = false
    var charging = false
    var battery: Bool { id == "mac" }
    var period: String { detail == "5 小时" ? "5 小时" : detail }
    var displayName: String { name == "Claude" ? "Claude 与 GPT" : name }
    var quotaTitle: String { period + (period.hasSuffix("额度") ? "剩余" : "配额剩余") }
    func expired(_ now: Date) -> Bool { reset.map { $0 <= now } ?? false }
    func percent(_ used: Bool = false) -> String {
        guard let left else { return "—" }
        let value = used ? 100 - left : left
        if value > 0 && value < 0.5 { return "<1%" }
        if value < 100 && value >= 99.5 { return ">99%" }
        return "\(Int(value.rounded()))%"
    }
    static let emptyMac = Meter(id: "mac", name: "Mac", detail: "未检测到电池")
}
enum Readings {
    static func codex(_ source: JSON) -> [Meter] {
        let root = source["rateLimits"] as? JSON ?? source
        var output = [Meter]()
        for key in ["primary", "secondary"] {
            guard let item = root[key] as? JSON,
                  let n = (item["usedPercent"] ?? item["used_percent"]) as? NSNumber,
                  (0...100).contains(n.doubleValue) else { continue }
            let mins = (item["windowDurationMins"] ?? item["window_minutes"]) as? Int ?? 0
            let duration: String
            switch mins {
            case 10080: duration = "每周"
            case 1440: duration = "每日"
            case 0: duration = key == "primary" ? "主额度" : "次额度"
            case let v where v % 60 == 0: duration = "\(v / 60) 小时"
            default: duration = "\(mins) 分钟"
            }
            let reset = ((item["resetsAt"] ?? item["resets_at"]) as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
            output.append(Meter(id:"codex-\(key)", name:"Codex", left:100 - n.doubleValue, reset:reset, detail:duration))
        }
        return output
    }
    static func gravity(_ data: JSON) -> [Meter] {
        guard let summary = data["response"] as? JSON,
              let groups = summary["groups"] as? [JSON] else { return [] }
        var results = [Meter]()
        let date = ISO8601DateFormatter(), precise = ISO8601DateFormatter()
        precise.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        for group in groups {
            let buckets = group["buckets"] as? [JSON] ?? []
            let names = (group["description"] as? String ?? "").components(separatedBy:": ").last ?? ""
            for row in buckets {
                guard let id = row["bucketId"] as? String, let window = row["window"] as? String,
                      let number = row["remainingFraction"] as? NSNumber, (0...1).contains(number.doubleValue) else { continue }
                let name: String
                if id.hasPrefix("gemini-") { name = "Gemini" }
                else if id.hasPrefix("3p-") { name = "Claude" }
                else { continue }
                let cycle: String
                switch window {
                case "weekly": cycle = "每周"
                case "5h": cycle = "5 小时"
                default: continue
                }
                let time = row["resetTime"] as? String ?? ""
                let reset = date.date(from:time) ?? precise.date(from:time)
                if !results.contains(where: { $0.id == "ag-"+id }) {
                    results.append(Meter(id:"ag-"+id,name:name,left:number.doubleValue*100,reset:reset,detail:cycle,
                                         models:names.isEmpty ? [] : names.components(separatedBy:", ")))
                }
            }
        }
        return results.sorted { ($0.name == "Gemini" ? 0 : 2) + ($0.detail == "每周" ? 0 : 1) <
                                ($1.name == "Gemini" ? 0 : 2) + ($1.detail == "每周" ? 0 : 1) }
    }
    static func battery() -> Meter {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return .emptyMac }
        for src in list {
            guard let dict = IOPSGetPowerSourceDescription(blob, src)?.takeUnretainedValue() as? JSON,
                  dict[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let n = dict[kIOPSCurrentCapacityKey] as? Int,
                  let max = dict[kIOPSMaxCapacityKey] as? Int, max > 0, (0...max).contains(n) else { continue }
            let ac = dict[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let charging = dict[kIOPSIsChargingKey] as? Bool ?? false
            let state = charging ? "充电中" : ac ? (n == max ? "已充满" : "已接电源") : "电池供电"
            let minutes = dict[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int ?? 0
            let eta = minutes > 0 && minutes < 2880 && (!ac || charging) ? "\(charging ? "充满还需" : "预计可用") \(minutes / 60) 小时 \(minutes % 60) 分" : ""
            return Meter(id:"mac",name:"Mac",left:Double(n)*100/Double(max),detail:state,models:eta.isEmpty ? [] : [eta],plugged:ac,charging:charging)
        }
        return .emptyMac
    }
}
