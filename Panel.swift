import AppKit
import SwiftUI

private let muted = Color.white.opacity(0.63)
private let mint = Color(red:0.32,green:0.91,blue:0.61)
private func stamp(_ time: Date, _ pattern: String) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier:"zh_CN"); f.dateFormat = pattern
    return f.string(from:time)
}
private func due(_ date:Date?) -> String {
    guard let date else { return "时间未知" }
    if Calendar.current.isDateInToday(date) { return "今天 " + stamp(date,"HH:mm") }
    if Calendar.current.isDateInTomorrow(date) { return "明天 " + stamp(date,"HH:mm") }
    return stamp(date,"M/d HH:mm")
}
private func ringTint(_ item:Meter) -> Color {
    if let left = item.left {
        if left <= 10 { return .red }
        if left <= 20 { return .yellow }
    }
    switch item.name {
    case "Codex": return Color(red:0.28,green:0.86,blue:0.97)
    case "Gemini": return Color(red:0.63,green:0.63,blue:1)
    case "Claude": return Color(red:1,green:0.64,blue:0.42)
    default: return mint
    }
}
struct Gem: Shape {
    func path(in rect:CGRect) -> Path {
        var path = Path()
        let x = rect.midX, y = rect.midY
        path.move(to:CGPoint(x:x,y:0))
        for corner in [CGPoint(x:2*x,y:y),CGPoint(x:x,y:2*y),CGPoint(x:0,y:y),CGPoint(x:x,y:0)] {
            path.addQuadCurve(to:corner,control:CGPoint(x:x,y:y))
        }
        return path
    }
}
struct Gauge: View {
    let meter: Meter
    let small: Bool
    let unavailable: Bool
    var body: some View {
        let size: CGFloat = small ? 38 : 56
        let weight: CGFloat = small ? 3.6 : 4.8
        let color = unavailable ? Color.gray : ringTint(meter)
        ZStack {
            Circle().stroke(color.opacity(0.18),lineWidth:weight)
            if let left = meter.left, left > 0 {
                Circle().trim(from:0,to:left/100).stroke(
                    AngularGradient(colors:[color.opacity(0.76),color,color],center:.center),
                    style: StrokeStyle(lineWidth:weight,lineCap:.round)
                ).rotationEffect(.degrees(-90)).animation(.easeOut(duration:0.45),value:left)
            }
            Group {
                switch meter.name {
                case "Gemini": Gem().fill(LinearGradient(colors:[.white,color],startPoint:.topTrailing,endPoint:.bottomLeading)).frame(width:size*0.50,height:size*0.50)
                case "Claude":
                    ZStack { ForEach(0..<12,id:\.self) { n in
                        Capsule().frame(width:size*0.053,height:size*(n % 2 == 0 ? 0.25 : 0.22)).offset(y:-size*0.115).rotationEffect(.degrees(Double(n)*30+10))
                    } }
                case "Codex": Image(systemName:"terminal.fill").font(.system(size:size*0.39,weight:.medium))
                case "Mac": Image(systemName:"laptopcomputer").font(.system(size:size*0.41,weight:.semibold))
                default: Image(systemName:"sparkles").font(.system(size:size*0.43))
                }
            }.foregroundStyle(color)
            if meter.plugged {
                Image(systemName:"bolt.fill").font(.system(size:small ? 9 : 12,weight:.bold)).foregroundColor(mint)
                    .frame(width:small ? 15 : 19,height:small ? 15 : 19).background(Circle().fill(Color(white:0.115)))
                    .offset(x:size*0.35,y:size*0.35)
            }
        }.frame(width:size,height:size).padding(3)
    }
}
struct PanelView: View {
    @ObservedObject var model: Monitor
    private var mini: Bool { model.compact && !model.detail }
    private var status: String {
        if model.waiting { return "正在读取" }
        if model.warning { return "部分数据待更新" }
        if let c = model.cDate, let g = model.gDate { return stamp(min(c,g),"HH:mm:ss") + " 同步" }
        return "未连接"
    }
    func tooltip(_ m:Meter) -> String {
        var rows = [m.battery ? m.name+" · "+m.detail : m.id.hasPrefix("ag-") ? "Antigravity · "+m.displayName+" · "+m.quotaTitle : "Codex · "+m.quotaTitle]
        if let error = model.issue(m) { rows.append(error) }
        if m.left != nil && !m.expired(model.now) {
            rows.append("剩余 "+value(m)+(m.battery ? "" : "　已用 "+m.percent(true)))
        }
        if let date = m.reset { rows.append(stamp(date,"M月d日 HH:mm:ss")+" 重置") }
        return (rows + m.models).joined(separator:"\n")
    }
    func tool(_ icon:String,_ help:String, _ action:@escaping ()->Void) -> some View {
        Button(action:action) {
            Image(systemName:icon).font(.system(size:12,weight:.semibold)).foregroundStyle(.white.opacity(0.84))
                .frame(width:23,height:23).contentShape(Circle()).background(Circle().fill(.white.opacity(0.075)))
        }.buttonStyle(.plain).help(help).accessibilityLabel(help)
    }
    var top: some View {
        HStack(spacing:7) {
            Circle().fill(model.warning ? Color.orange : model.waiting ? Color.gray : mint).frame(width:7,height:7)
            Text("电量与配额剩余").font(.system(size:14,weight:.semibold))
            Text(status).font(.system(size:11)).foregroundStyle(muted).monospacedDigit()
            Spacer()
            tool(model.busy ? "hourglass" : "arrow.clockwise","立即刷新",model.manuallyRefresh)
            tool(model.detail ? "chevron.up" : "chevron.down","查看额度和重置详情",model.toggleDetail)
            tool("ellipsis","显示选项与退出") { model.showMenu?() }
        }.padding(.horizontal,7)
    }
    private var gap: CGFloat { mini ? 12 : 14 }
    private var cellWidth: CGFloat { (model.width - 24 - gap) / 4 }
    private func heading(_ text:String) -> some View {
        HStack(spacing:6) {
            Rectangle().fill(.white.opacity(0.17)).frame(height:1)
            Text(text).fixedSize()
            Rectangle().fill(.white.opacity(0.17)).frame(height:1)
        }.font(.system(size:11,weight:.medium)).foregroundStyle(muted)
            .padding(.horizontal,6).frame(height:14).padding(.bottom,8)
    }
    private var rings: some View {
        HStack(alignment:.top,spacing:0) {
            VStack(spacing:0) {
                if !mini { heading("本机电量") }
                column(model.battery)
            }.frame(width:cellWidth)
            Rectangle().fill(.white.opacity(0.23)).frame(width:1,height:mini ? 104 : 185)
                .frame(width:gap).padding(.top,mini ? 3 : 6)
            VStack(spacing:0) {
                if !mini { heading("OpenAI") }
                column(model.mainCodex)
            }.frame(width:cellWidth)
            VStack(spacing:0) {
                if !mini { heading("Antigravity") }
                HStack(alignment:.top,spacing:0) {
                    ForEach(Array(model.meters.dropFirst(2))) { item in column(item).frame(width:cellWidth) }
                }
            }.frame(width:cellWidth*2)
        }
    }
    private func countdown(_ date:Date?) -> String {
        guard let date else { return "" }
        let minutes = Int(ceil(date.timeIntervalSince(model.now)/60))
        guard minutes > 0 else { return "等待确认" }
        if minutes >= 1440 { return "还剩 \(minutes/1440)天\(minutes%1440/60)时" }
        if minutes >= 60 { return "还剩 \(minutes/60)时\(minutes%60)分" }
        return "还剩 \(minutes)分钟"
    }
    private func value(_ m:Meter) -> String {
        if m.expired(model.now) || m.left == nil { return "—" }
        return m.percent()
    }
    private func timing(_ m:Meter) -> String {
        if let hint = model.issue(m) { return m.expired(model.now) ? "等待确认" : m.left != nil ? "上次读数" : hint }
        if m.reset == nil { return m.left == 100 ? "已满" : "未提供时间" }
        return due(m.reset)+" 重置"
    }
    private func caption(_ m:Meter) -> String {
        if m.battery { return m.detail }
        return mini ? m.period+"剩余" : m.quotaTitle
    }
    private func secondaryRow(_ second:Meter) -> some View {
        VStack(spacing:2) {
            HStack(spacing:4) {
                Text(mini && second.period == "5 小时" ? "5小时" : second.period+"剩余").font(.system(size:mini ? 9 : 10,weight:.medium))
                Text(value(second)).font(.system(size:mini ? 11 : 13,weight:.semibold,design:.rounded))
            }.foregroundStyle(model.issue(second) == nil ? ringTint(second) : muted)
            if !mini { Text(timing(second)).font(.system(size:10)).monospacedDigit().foregroundStyle(muted) }
        }.help(tooltip(second)).accessibilityLabel(second.quotaTitle+value(second))
    }
    func column(_ m:Meter) -> some View {
        let stale = model.issue(m) != nil
        let second = model.secondary(m)
        return VStack(spacing:0) {
            Gauge(meter:m,small:mini,unavailable:stale)
            Text(m.displayName).font(.system(size:mini ? 10.5 : 12,weight:.semibold))
                .foregroundStyle(.white.opacity(0.92)).padding(.top,mini ? 3 : 5)
            Text(caption(m)).font(.system(size:mini ? 9 : 10.5,weight:.medium))
                .foregroundStyle(muted).padding(.top,mini ? 2 : 4)
            Text(value(m)).font(.system(size:mini ? 16 : 21,weight:.semibold,design:.rounded)).monospacedDigit()
                .foregroundStyle(stale ? muted : .white).contentTransition(.numericText()).padding(.top,1)
            if !mini {
                Group {
                    if m.battery {
                        Text(m.left == nil ? "—" : m.plugged ? "外接电源" : "未接电源")
                    } else { Text(timing(m)) }
                }.font(.system(size:10)).foregroundStyle(muted).monospacedDigit().padding(.top,1)
            }
            if let second {
                secondaryRow(second).padding(.top,mini ? 3 : 7)
            } else if !mini && !m.battery && m.left != nil && !m.expired(model.now) {
                Text("已用 "+m.percent(true)).font(.system(size:11)).foregroundStyle(muted).padding(.top,8)

            }
        }.lineLimit(1).minimumScaleFactor(0.76).frame(maxWidth:.infinity).contentShape(Rectangle())
        .onTapGesture { model.toggleDetail() }.help(tooltip(m)).accessibilityElement(children:.combine)
    }
    private var synced: String {
        let c = model.cDate.map { stamp($0,"HH:mm:ss") } ?? "—"
        let g = model.gDate.map { stamp($0,"HH:mm:ss") } ?? "—"
        return "上次同步    Codex  "+c+"    Antigravity  "+g
    }
    var breakdown: some View {
        VStack(alignment:.leading,spacing:6) {
            Divider().overlay(.white.opacity(0.1))
            HStack {
                Image(systemName:"laptopcomputer").foregroundStyle(mint)
                Text("Mac  "+model.battery.percent()).fontWeight(.medium)
                Spacer()
                Text(model.battery.detail).foregroundStyle(muted)
            }.font(.system(size:12))
            Divider().overlay(.white.opacity(0.08))
            HStack {
                Text("额度明细").fontWeight(.semibold)
                Spacer()
                Text("剩余 / 已用").foregroundStyle(muted).frame(width:94)
                Text("重置时间").foregroundStyle(muted).frame(width:94,alignment:.trailing)
            }.font(.system(size:11))
            ScrollView {
                VStack(alignment:.leading,spacing:5) {
                    ForEach([model.cError,model.gError].compactMap{$0},id:\.self) { s in Text(s).foregroundColor(.orange) }
                    ForEach(model.details) { m in
                        HStack(spacing:5) {
                            Circle().fill(ringTint(m)).frame(width:6,height:6)
                            Text(m.displayName+" · "+m.period+"配额").lineLimit(1)
                            Spacer(minLength:1)
                            Text(m.expired(model.now) || m.left == nil ? "—" : m.percent()+" / "+m.percent(true)).frame(width:94)
                            VStack(alignment:.trailing,spacing:1) {
                                Text(m.expired(model.now) ? "待更新" : m.reset == nil ? (m.left == 100 ? "已满" : "—") : due(m.reset))
                                Text(countdown(m.reset)).font(.system(size:9.5)).foregroundStyle(muted)
                            }.frame(width:94,alignment:.trailing)
                        }.monospacedDigit().foregroundColor(model.issue(m) != nil ? .gray : .white).help(tooltip(m))
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.font(.system(size:11.5))
            Text(synced)
                .font(.system(size:10)).foregroundStyle(muted)
            Text("AI 圆环显示每列大字的剩余比例  ·  本地时间").font(.system(size:10)).foregroundStyle(muted)
        }.padding(.horizontal,8).padding(.top,4).frame(height:257)
    }
    var body: some View {
        VStack(spacing:0) {
            if !mini {
                top.frame(height:23).padding(.bottom,10)
            }
            rings
            if model.detail { breakdown.padding(.top,7) }
        }
        .padding(.horizontal,12).frame(width:model.width,height:model.height)
        .foregroundStyle(.white)
        .background(
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                LinearGradient(colors:[Color(red:0.13,green:0.16,blue:0.20).opacity(0.91),Color(red:0.062,green:0.071,blue:0.088).opacity(0.95)],startPoint:.topLeading,endPoint:.bottomTrailing)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius:mini ? 23 : 27,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:mini ? 23 : 27,style:.continuous).strokeBorder(.white.opacity(0.14),lineWidth:1))
        .environment(\.colorScheme,.dark)
    }
}
