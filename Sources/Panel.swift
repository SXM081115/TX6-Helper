import SwiftUI
import ServiceManagement
import AppKit

enum Ink {
    static let bg=Color(red:0.066,green:0.079,blue:0.103)
    static let panel=Color(red:0.112,green:0.130,blue:0.160)
    static let low=Color(red:0.655,green:0.696,blue:0.75)
    static let green=Color(red:0.43,green:0.917,blue:0.775)
    static let blue=Color(red:0.53,green:0.72,blue:1)
    static let gold=Color(red:1,green:0.755,blue:0.411)
    static let rule=Color.white.opacity(0.09)
}
struct BoltMark:Shape {
    func path(in r:CGRect)->Path {
        var p=Path()
        for polygon in [[(0.02,0.20),(0.91,0.04),(0.67,0.37),(0.51,0.40),(0.22,0.94),(0.30,0.43),(0.02,0.48)],
                        [(0.61,0.49),(0.94,0.43),(0.40,0.97)]] {
            p.addLines(polygon.map{CGPoint(x:$0.0*r.width,y:$0.1*r.height)}); p.closeSubpath()
        }
        return p
    }
}
extension View {
    func card(_ padding:CGFloat=14)->some View {
        self.padding(padding).frame(maxWidth:.infinity,alignment:.leading)
            .background(Ink.panel,in:RoundedRectangle(cornerRadius:15,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(Color.white.opacity(0.048),lineWidth:1))
    }
    func detail(_ size:CGFloat=12)->some View {font(.system(size:size,weight:.medium)).foregroundStyle(Ink.low)}
}
struct PowerToggle:ToggleStyle {
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration)->some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule().fill(configuration.isOn ? Ink.green:Color.white.opacity(0.19))
                .frame(width:37,height:22)
                .overlay(alignment:configuration.isOn ? .trailing:.leading) {
                    Circle().fill(configuration.isOn ? Ink.bg:Color.white).frame(width:16,height:16).padding(3)
                }.opacity(enabled ? 1:0.45)
                .animation(.easeOut(duration:0.15),value:configuration.isOn)
        }.buttonStyle(.plain).accessibilityRepresentation { Toggle(isOn:configuration.$isOn){configuration.label}.toggleStyle(.switch) }
            .accessibilityValue(configuration.isOn ? "已开":"已关")
    }
}
struct Press:ButtonStyle {
    var active:Bool=false
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label.contentShape(Rectangle())
            .foregroundStyle(active ? Ink.bg : Color.white.opacity(0.93))
            .background(active ? Ink.green:Color.white.opacity(configuration.isPressed ? 0.17:0.079),in:RoundedRectangle(cornerRadius:9))
            .opacity(!enabled && !active ? 0.52:configuration.isPressed ? 0.8:1)
    }
}
struct Trend:View {
    var values:[Double],color:Color
    var body:some View {
        Canvas { ctx,sz in
            for i in 1...3 {
                let y=sz.height*CGFloat(i)/3
                var line=Path();line.move(to:CGPoint(x:0,y:y));line.addLine(to:CGPoint(x:sz.width,y:y))
                ctx.stroke(line,with:.color(.white.opacity(0.12)),style:StrokeStyle(lineWidth:0.6,dash:[3,4]))
            }
            guard !values.isEmpty else {return}
            var pts=[CGPoint]()
            let step:CGFloat=(sz.width-6)/CGFloat(max(8,values.count-1))
            for (i,v) in values.enumerated() {
                let fraction=CGFloat(min(max(v,0),100))/100
                let y:CGFloat=(sz.height-6)*(1-fraction)+3
                let x:CGFloat=sz.width-3-step*CGFloat(values.count-1-i)
                pts.append(CGPoint(x:x,y:y))
            }
            var line=Path()
            line.move(to:pts[0])
            for pt in pts.dropFirst() {line.addLine(to:pt)}
            var area=line
            area.addLine(to:CGPoint(x:pts.last!.x,y:sz.height));area.addLine(to:CGPoint(x:pts.first!.x,y:sz.height));area.closeSubpath()
            ctx.fill(area,with:.linearGradient(Gradient(colors:[color.opacity(0.5),color.opacity(0.035)]),startPoint:.zero,endPoint:CGPoint(x:0,y:sz.height)))
            ctx.stroke(line,with:.color(color),style:StrokeStyle(lineWidth:1.8,lineCap:.round,lineJoin:.round))
            ctx.fill(Path(ellipseIn:CGRect(x:pts.last!.x-2.5,y:pts.last!.y-2.5,width:5,height:5)),with:.color(color))
        }.frame(height:38).accessibilityHidden(true)
    }
}
struct Meter:View {
    let name:String,icon:String,detailText:String,sub:String
    let color:Color, value:Double?, values:[Double]
    var body:some View {
        VStack(alignment:.leading,spacing:7){
            HStack(spacing:6){
                Image(systemName:icon).foregroundStyle(color).font(.system(size:14,weight:.medium))
                Text(name).font(.system(size:12,weight:.bold)).tracking(0.4)
                Spacer()
                Text(detailText).detail(11).lineLimit(1).minimumScaleFactor(0.78)
            }
            HStack(alignment:.firstTextBaseline,spacing:4){
                Text(value.map{String(Int($0.rounded()))} ?? "—").font(.system(size:33,weight:.semibold,design:.rounded)).monospacedDigit()
                Text("%").font(.system(size:16,weight:.medium)).foregroundStyle(color)
            }
            Trend(values:values,color:color)
            Text(sub).detail(11.5).lineLimit(1).minimumScaleFactor(0.81).monospacedDigit()
        }.card(13)
    }
}
struct FanGraph:View {
    let c:Curve
    let edit:(Int,Int)->Void
    let base:Curve?
    let color:Color
    var body:some View {
        VStack(spacing:5){
            HStack(spacing:0) {
                ForEach(0..<8,id:\.self) {i in
                    Text("\(c.y[i])").monospacedDigit().frame(maxWidth:.infinity)
                }
            }.font(.system(size:12,weight:.semibold)).foregroundStyle(color)
            GeometryReader { g in
                let width=g.size.width/8
                let h=g.size.height-16
                ZStack {
                    Canvas {ctx,size in
                        for i in 0...4 {
                            let y=8+h*CGFloat(i)/4
                            var p=Path();p.move(to:CGPoint(x:width/2,y:y));p.addLine(to:CGPoint(x:size.width-width/2,y:y))
                            ctx.stroke(p,with:.color(Ink.rule),style:StrokeStyle(lineWidth:1,dash:[3,4]))
                        }
                        for curve in [base,c].compactMap({$0}) {
                            var p=Path()
                            for i in 0..<8 {
                                let point=CGPoint(x:width*(CGFloat(i)+0.5),y:8+h*(1-Double(curve.y[i])/100))
                                if i==0 {p.move(to:point)} else {p.addLine(to:point)}
                            }
                            let isMain=curve==c
                            ctx.stroke(p,with:.color(isMain ? color:Ink.low),style:StrokeStyle(lineWidth:isMain ? 2:1,dash:isMain ? []:[4,4]))
                        }
                    }
                    ForEach(0..<8,id:\.self){ i in
                        Circle().strokeBorder(color,lineWidth:2).background(Circle().fill(Ink.panel))
                            .frame(width:12,height:12).frame(width:width,height:30).contentShape(Rectangle())
                            .position(x:width*(CGFloat(i)+0.5),y:8+h*(1-Double(c.y[i])/100))
                            .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("graph")).onChanged{v in
                                edit(i,Int((100*(1-(v.location.y-8)/h)).rounded()))
                            })
                            .accessibilityLabel("\(c.t[i]) 度").accessibilityValue("\(c.y[i])%")
                            .accessibilityAdjustableAction{direction in edit(i,c.y[i]+(direction == .increment ? 1:-1))}
                    }
                }.coordinateSpace(name:"graph")
            }.frame(height:118)
            HStack(spacing:0){
                ForEach(0..<8,id:\.self){i in Text("\(c.t[i])°").monospacedDigit().frame(maxWidth:.infinity)}
            }.detail(11)
        }
    }
}
struct Panel:View {
    @ObservedObject var m:Dashboard
    @State private var askCurve=false
    private var s:Sensors {m.s}
    private var x:Sample {m.sample}
    private let width:CGFloat=402
    var body:some View {
        VStack(spacing:0){
            header.padding(.bottom,14)
            tabs.padding(.bottom,15)
            Group {
                switch m.page {
                case .home: home
                case .fans: fans
                case .auto: automation
                case .setup: device
                }
            }.frame(maxWidth:.infinity,minHeight:400,alignment:.top)
            footer.padding(.top,12)
        }.padding(.horizontal,16).padding(.vertical,15)
            .frame(width:width).foregroundStyle(.white)
            .background(Ink.bg)
            .font(.system(size:13,weight:.medium)).tint(Ink.green)
            .buttonStyle(.plain).toggleStyle(PowerToggle()).controlSize(.small)
            .environment(\.colorScheme,.dark)
            .onAppear{m.visible=true;m.tick(force:true)}
            .onDisappear{m.visible=false;askCurve=false}
            .onChange(of:m.page){_,_ in askCurve=false;m.loadCooling()}
            .onChange(of:m.fan){_,_ in askCurve=false}
            .onChange(of:m.activeFanMode){_,_ in askCurve=false}
            .onChange(of:m.curveProfile){_,_ in askCurve=false}
    }
    var header:some View {
        HStack(spacing:10){
            BoltMark().fill(Ink.green).frame(width:32,height:32)
            VStack(alignment:.leading,spacing:2){
                Text("TX Helper").font(.system(size:19,weight:.bold,design:.rounded)).tracking(0.2)
                Text("性能与散热").detail(11)
            }
            Spacer()
            HStack(spacing:6){
                Image(systemName:x.ac==true ? "powerplug.fill":"battery.75percent")
                    .foregroundStyle(x.ac==true ? Ink.green:Ink.low)
                Text(x.ac.map{$0 ? "已接电源" : "电池"} ?? "电源")
                Text(x.battery.map{"\($0)%"} ?? "").monospacedDigit().bold()
            }.font(.system(size:11.5)).padding(.horizontal,11).padding(.vertical,7)
                .background(.white.opacity(0.064),in:Capsule())
        }
    }
    var tabs:some View {
        HStack(spacing:0){
            ForEach(SectionPage.allCases,id:\.self){ page in
                Button {m.page=page} label:{
                    Text(page.rawValue).font(.system(size:13,weight:.semibold))
                        .foregroundStyle(m.page==page ? Color.white:Ink.low)
                        .frame(maxWidth:.infinity).frame(height:30)
                        .background(m.page==page ? Color.white.opacity(0.113):Color.clear,in:RoundedRectangle(cornerRadius:8))
                        .contentShape(Rectangle())
                }
            }
        }.padding(3).background(Color.black.opacity(0.22),in:RoundedRectangle(cornerRadius:11))
    }
    @ViewBuilder func title(_ text:String,_ icon:String,_ info:String="")->some View {
        HStack(spacing:9){
            Image(systemName:icon).font(.system(size:14,weight:.medium)).frame(width:18).foregroundStyle(Ink.low)
            VStack(alignment:.leading,spacing:4){
                Text(text).font(.system(size:13,weight:.semibold))
                if !info.isEmpty {Text(info).detail(11).lineLimit(2).fixedSize(horizontal:false,vertical:true)}
            }
            Spacer(minLength:2)
        }
    }
    func tag(_ text:String,action:@escaping ()->Void)->some View {
        Button(action:action){ HStack(spacing:4){Text(text);Image(systemName:"chevron.right").font(.system(size:9,weight:.bold))}
                .foregroundStyle(Ink.green).font(.system(size:12,weight:.medium)) }
    }
    var home:some View {
        VStack(spacing:12){
            HStack(spacing:10){
                Meter(name:"CPU",icon:"cpu",detailText:HardwareName.cpu,sub:cpuText,color:Ink.green,value:x.cpu,values:m.cpuHistory)
                Meter(name:"GPU",icon:"square.stack.3d.up",detailText:x.gpuName,sub:gpuText,color:Ink.blue,value:x.gpu,values:m.gpuHistory)
            }
            modeControl
            powerControls
            if !s.canMode {
                VStack(spacing:12) {
                    pair("处理器",HardwareName.cores)
                    if x.battery != nil {pair("电池",chargeDetail)}
                    if !x.rates.isEmpty {pair("显示器",x.rates.joined(separator:" · "))}
                    HStack {Text("系统监测").detail();Spacer();tag("设备信息"){m.page = .setup}}
                }.card()
            }
        }
    }
    @ViewBuilder var modeControl:some View {
        if s.canMode {
            VStack(spacing:12){
                HStack{
                    Text("性能模式").font(.system(size:14,weight:.semibold))
                    Spacer()
                    if m.bothAC {Text(m.manualCooling ? "自定义散热":"自动调速").detail()}
                    else {Text("增强模式需接通电源").detail(11)}
                }
                HStack(spacing:7){
                    ForEach(Mode.allCases){ mode in
                        Button{m.setMode(mode)} label:{
                            HStack(spacing:6){Image(systemName:mode.symbol);Text(mode.name)}
                                .font(.system(size:13,weight:.semibold)).frame(maxWidth:.infinity).frame(height:37)
                        }.buttonStyle(Press(active:m.selectedMode==mode)).disabled(m.busy || !mode.eligible(ac:m.bothAC))
                        .help(mode.name+"模式")
                    }
                }
            }.card()
        }
    }
    @ViewBuilder var powerControls:some View {
        if m.hasBoost || s.canLimit {
            VStack(spacing:12){
                if m.hasBoost {
                    HStack{
                        title("GPU Boost","bolt.horizontal.fill",m.boostInfo)
                        Toggle("GPU Boost",isOn:Binding(get:{m.boosting},set:{ if $0 {m.startBoost()} else {m.endBoost()} })).labelsHidden().disabled(m.waiting || (!m.canBoost && !m.boosting))
                    }
                }
                if m.hasBoost && s.canLimit {Divider()}
                if s.canLimit {
                    HStack(spacing:4){
                        title("充电上限","battery.75percent",chargeDetail)
                        ForEach(m.currentLimitChoices,id:\.self){ n in
                            Button{m.setLimit(n)} label:{Text("\(n)%").font(.system(size:11.5,weight:.semibold)).frame(width:49,height:27)}
                                .buttonStyle(Press(active:m.selectedLimit==n)).disabled(!s.canLimit || m.busy)
                        }
                    }
                }
            }.card()
        }
    }
    var chargeDetail:String {
        if x.ac==false {return "电池供电"}
        if x.charging==true {return "正在充电"}
        if x.battery==100 {return "电池已充满"}
        return x.charging==false ? "已接电源 · 未充电" : "电池保护"
    }
    var cpuText:String {
        var t=[String]()
        if let v=s.mhz { t.append(String(format:"%.2f GHz",Double(v)/1000)) }
        if let w=s.watts {t.append(String(format:"%.1f W",w))}
        if let v=s.cpuTemp {t.append("\(v)°")}
        return t.isEmpty ? HardwareName.cores : t.joined(separator:"  ·  ")
    }
    var gpuText:String {
        var t=[String]()
        if let n=x.vram {t.append("显存 \(n)%")}
        if let n=s.gpuTemp {t.append("\(n)°C")} else if let mb=x.memoryMB,mb>0 {t.append(String(format:"%.0f GB",Double(mb)/1024))}
        return t.isEmpty ? "暂无数据":t.joined(separator:"  ·  ")
    }
    func rpm(_ f:Fan)->String {
        (f == .cpu ? s.cpuFan:s.gpuFan).map{"\($0) RPM"} ?? "— RPM"
    }
    var fans:some View {
        VStack(spacing:12){
            HStack(spacing:9){
                ForEach(Fan.allCases){ f in
                    Button{m.fan=f} label:{
                        HStack(spacing:7){
                            Image(systemName:"fanblades.fill").font(.system(size:17))
                            Text(f.name).bold()
                            Spacer()
                            Text(rpm(f)).monospacedDigit().font(.system(size:12,weight:.medium))
                        }.padding(12)
                    }.buttonStyle(Press(active:f==m.fan)).disabled(m.busy)
                }
            }
            VStack(spacing:12){
                HStack{
                    Text(m.viewingPreset ? "原厂曲线预览" : (m.cooling.custom.isEmpty ? "自动调速":"自定义调速")).font(.system(size:14,weight:.semibold))
                    Spacer()
                    if !m.canPair,let mode=m.activeFanMode {Text(mode.name+"模式").detail()}
                    if m.canPair && s.canMode {
                        ForEach(Mode.allCases) { mode in
                            Button{m.preview(mode)} label:{Text(mode.name).font(.system(size:11)).frame(width:52,height:26)}
                                .buttonStyle(Press(active:m.previewMode==mode)).disabled(m.busy)
                        }
                    }
                }
                if let c=m.cooling.draft[m.fan],let base=m.cooling.factory[m.fan] {
                    HStack{
                        Text("转速占比 (%)").detail(11)
                        Spacer()
                        Text("温度 (°C)").detail(11)
                    }
                    FanGraph(c:c,edit:{m.cooling.edit(m.fan,$0,$1)},base:base,color:m.fan == .cpu ? Ink.green : Ink.blue)
                        .disabled(m.busy || askCurve || m.viewingPreset || (m.canPair && !m.cooling.ready))
                    curveActions
                } else {
                    automaticCooling
                }
            }.card()
            if !m.cooling.custom.isEmpty,let mode=m.activeFanMode {
                Button{m.setMode(mode)} label:{Text("恢复自动调速").frame(maxWidth:.infinity).frame(height:32)}
                    .buttonStyle(Press()).disabled(m.busy || !mode.eligible(ac:m.bothAC))
            }
        }
    }
    var automaticCooling:some View {
        VStack(spacing:12) {
            Image(systemName:"fanblades").font(.system(size:35,weight:.light)).foregroundStyle(Ink.green).padding(.top,24)
            if m.cooling.loading {
                Text("正在载入风扇曲线…").detail()
            } else if !s.canMode {
                Text("风扇由系统自动管理").detail()
            } else if !m.canPair && s.mode==nil {
                Text("重启后可编辑风扇曲线").detail()
            } else if m.curveProfile==nil {
                Text("选择性能模式后可调整风扇曲线").detail()
                tag("选择性能模式"){m.page = .home}
            } else if m.cooling.attempted {
                Text("当前模式使用自动调速").detail()
                tag("重新载入曲线"){m.loadCooling(retry:true)}
            } else {
                Text("风扇转速随温度自动调整").detail()
            }
        }.frame(maxWidth:.infinity,minHeight:190)
    }
    @ViewBuilder var curveActions:some View {
        if m.viewingPreset {
            Button{m.setMode(m.previewMode)} label:{
                Text("启用\(m.previewMode.name)模式").frame(maxWidth:.infinity).frame(height:32)
            }.buttonStyle(Press(active:true)).disabled(m.busy || !m.previewMode.eligible(ac:m.bothAC))
        } else if m.canPair && !m.cooling.ready {
            HStack{Text("自动调速").detail();Spacer();tag("重新载入曲线"){m.loadCooling(retry:true)}}
        } else if askCurve {
            let mode=m.activeFanMode?.name ?? ""
            let target=m.canPair ? "CPU 和 GPU" : m.fan.name
            Text("将曲线应用至\(mode)模式的 \(target) 风扇？").detail()
            HStack{
                Button{askCurve=false} label:{Text("取消").frame(maxWidth:.infinity).frame(height:32)}.buttonStyle(Press())
                Button{askCurve=false;m.applyCurve()} label:{Text("确认应用").frame(maxWidth:.infinity).frame(height:32)}
                    .buttonStyle(Press(active:true)).disabled(!m.bothAC || m.busy)
            }
        } else {
            Text(!m.bothAC ? "接通电源后可应用曲线。" : (m.cooling.draft[m.fan] == m.cooling.factory[m.fan] ? "向上拖动控制点，提高对应温度下的转速。" : "拖动控制点调整转速。虚线为原厂曲线。")).detail(11.5)
            HStack {
                Button{m.cooling.draft=m.cooling.saved} label:{
                    Text("撤销更改").frame(maxWidth:.infinity).frame(height:32)
                }.buttonStyle(Press()).disabled(!m.cooling.changed)
                Button{askCurve=true} label:{Text("应用曲线").frame(maxWidth:.infinity).frame(height:32)}
                    .buttonStyle(Press(active:m.hasEdits && m.bothAC)).disabled(!m.hasEdits || !m.bothAC)
            }.disabled(m.busy)
        }
    }
    func modePicker(_ name:String,_ selection:Binding<Mode>,ac:Bool)->some View {
        HStack {
            Text(name).detail()
            Spacer()
            ForEach(Mode.allCases.filter{$0.eligible(ac:ac)}) { mode in
                Button{selection.wrappedValue=mode} label:{ Text(mode.name).frame(width:60,height:27)}
                    .buttonStyle(Press(active:mode==selection.wrappedValue))
            }
        }
    }
    var automation:some View {
        VStack(spacing:12){
            if s.canMode || m.auto {VStack(spacing:12){
                HStack {title("自动切换模式","arrow.left.arrow.right","按供电方式选择性能模式");Toggle("自动切换模式",isOn:$m.auto).labelsHidden().disabled(!m.auto && !s.canMode)}
                Divider()
                modePicker("接通电源",$m.plugged,ac:true)
                modePicker("使用电池",$m.unplugged,ac:false)
            }.card()}
            if s.canLimit || m.restoreLimit {VStack(spacing:12){
                HStack {title("自动设置充电上限","battery.75percent","启动和唤醒时应用");Toggle("自动设置充电上限",isOn:$m.restoreLimit).labelsHidden().disabled(!m.restoreLimit && !s.canLimit)}
                HStack {
                    ForEach(m.currentLimitChoices,id:\.self){ n in
                        Button{m.limitChoice=n} label:{Text("\(n)%").frame(maxWidth:.infinity).frame(height:29)}.buttonStyle(Press(active:m.limitChoice==n))
                    }
                }
            }.card()}
            HStack{
                title("登录时启动","power","登录后在菜单栏显示 TX")
                Toggle("登录时启动",isOn:Binding(get:{m.login},set:m.toggleLogin)).labelsHidden()
            }.card()
            if !s.connected {HStack{Text("硬件自动化需要兼容的控制驱动。").detail();Spacer();tag("查看"){m.page = .setup}}.padding(.horizontal,4)}
        }
    }
    func pair(_ label:String,_ value:String)->some View {
        HStack{
            Text(label).detail()
            Spacer()
            Text(value).font(.system(size:12,weight:.medium)).monospacedDigit().lineLimit(2).multilineTextAlignment(.trailing).minimumScaleFactor(0.8)
        }
    }
    var device:some View {
        VStack(spacing:11){
            VStack(alignment:.leading,spacing:10){
                HStack {title("设备控制","cpu",s.status);Button{m.tick(force:true)} label:{Image(systemName:"arrow.clockwise").padding(7)}.buttonStyle(Press()).help("刷新")}
                if let mode=m.selectedMode {pair("性能模式",mode.name)}
                if let limit=m.selectedLimit {pair("充电上限","\(limit)%")}
                Button{openInfo()} label:{HStack{Image(systemName:"book");Text("使用指南")}.frame(maxWidth:.infinity).frame(height:31)}.buttonStyle(Press(active:true))
            }.card()
            VStack(spacing:10){
                pair("显示输出",x.rates.isEmpty ? "—":x.rates.joined(separator:"  ·  "))
                pair("显卡",x.gpuName.isEmpty ? "—":x.gpuName)
                pair("电池健康度",x.health.map{"\($0)%"} ?? "—")
                pair("循环次数",x.cycles.map(String.init) ?? "—")
                Divider()
                pair("CPU / GPU 温度",(s.cpuTemp.map{"\($0) °C"} ?? "—")+"   /   "+(s.gpuTemp.map{"\($0) °C"} ?? "—"))
                pair("CPU 封装功耗",s.watts.map{String(format:"%.1f W",$0)} ?? "—")
                pair("采样核心频率",s.mhz.map{"\($0) MHz"} ?? "—")
            }.card()
            HStack{
                Text("TX Helper  1.2").detail(11)
                Spacer()
                tag("复制诊断"){copyInfo()}
            }.padding(.horizontal,4)
        }
    }
    func openInfo(){
        guard let u=Bundle.main.url(forResource:"使用说明",withExtension:"txt") else {m.message("使用指南不可用");return}
        NSWorkspace.shared.open(u)
    }
    func copyInfo(){
        let b=NSPasteboard.general;b.clearContents()
        let report=["TX Helper 1.2",HardwareName.cpu+" · "+x.gpuName,ProcessInfo.processInfo.operatingSystemVersionString,s.status,
                    "驱动版本 \(s.revision)",
                    (x.ac.map{$0 ? "接通电源":"电池供电"} ?? "电源状态未知")+" · "+x.rates.joined(separator:", "),
                    "档位 "+s.modeText(m.acceptedMode)+" · 充电 "+s.limitText(m.acceptedLimit),
                    cpuText+" · "+gpuText,"CPU "+rpm(.cpu)+" · GPU "+rpm(.gpu)]
        b.setString(report.joined(separator:"\n"),forType:.string);m.message("诊断信息已复制")
    }
    var footer:some View {
        HStack(spacing:7){
            Circle().fill(m.busy ? Ink.blue:(s.connected ? Ink.green:Ink.gold)).frame(width:6,height:6)
            Text(m.notice ?? (m.busy ? "正在应用…" : s.connected ? "运行正常" : s.status)).detail(11.5)
                .lineLimit(1).minimumScaleFactor(0.78)
            Spacer()
            Button{m.endBoost();NSApplication.shared.terminate(nil)} label:{Image(systemName:"power").foregroundStyle(Ink.low).frame(width:24,height:21)}.help("退出 TX Helper").keyboardShortcut("q")
        }.padding(.horizontal,4)
    }
}
