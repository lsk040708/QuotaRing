import Foundation
import AppKit
func check(_ condition: Bool,_ message:String) {
    if !condition { print("FAIL",message); exit(1) }
}
let fake: JSON = ["rateLimits":["primary":["usedPercent":99,"windowDurationMins":300,"resetsAt":1],"secondary":["usedPercent":5,"windowDurationMins":10080,"resetsAt":1999999999]]]
let two = Readings.codex(fake)
check(two.count == 2 && two[0].left == 1 && two[0].expired(Date()) && two[1].left == 95,"codex windows")
check(Readings.codex(["primary":["usedPercent":0]]).first?.left == 100,"unexpected quota refill")
check(Readings.codex(["primary":["usedPercent":125]]).isEmpty,"invalid quota")
let fakeGroups: [JSON] = [
    ["buckets":[["bucketId":"3p-5h","window":"5h","remainingFraction":1],["bucketId":"3p-weekly","window":"weekly","remainingFraction":1]]],
    ["buckets":[["bucketId":"gemini-5h","window":"5h","remainingFraction":0.816,"resetTime":"2030-02-11T07:00:00Z"],
                ["bucketId":"gemini-weekly","window":"weekly","remainingFraction":0.627,"resetTime":"2030-02-13T12:30:00.500Z"]]]
]
let group = Readings.gravity(["response":["groups":fakeGroups]])
check(group.count == 4 && group[0].percent() == "63%" && group[1].percent() == "82%", "weekly and 5h")
check(group[0].reset != group[1].reset && group[0].reset != nil,"independent resets")
check(group[2].reset == nil && group[3].reset == nil && group[2].detail == "每周" && group[3].detail == "5 小时", "same percentages different windows")
let model = Monitor()
model.gravity = group
check(model.meters.map(\.name) == ["Mac","Codex","Gemini","Claude"],"four columns")
check(model.secondary(model.meters[2])?.percent() == "82%" && model.meters[2].percent() == "63%","weekly ring and 5h label")
model.gravity = [group[1]]
check(model.meters[2].left == nil && model.secondary(model.meters[2])?.percent() == "82%", "missing weekly is never substituted")
model.codex = two
check(model.mainCodex.detail == "每周" && model.secondary(model.mainCodex)?.detail == "5 小时","Codex label")
print("Parser tests passed")
if CommandLine.arguments.contains("--live") {
    let monitor = Monitor()
    var count = 0
    var prevC: Date?, prevG: Date?
    monitor.onUpdate = {
        if let error = monitor.cError ?? monitor.gError { print("service error",error);monitor.stop();exit(2) }
        guard let c = monitor.cDate, let g = monitor.gDate,c != prevC,g != prevG else { return }
        prevC = c; prevG = g
        count += 1
        print("Update",count,Date())
        for m in [monitor.battery] + monitor.details { print(m.name,m.percent(),m.detail,m.reset?.description ?? "-",m.models.count) }
        fflush(stdout)
        if count == 2 { monitor.stop();exit(0) }
    }
    monitor.start()
    RunLoop.main.run(until:Date().addingTimeInterval(82))
    print("timed out");monitor.stop();exit(3)
}
