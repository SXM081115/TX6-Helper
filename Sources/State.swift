import SwiftUI
import ServiceManagement

enum SectionPage:String,CaseIterable { case home="概览", fans="散热", auto="自动化", setup="设备" }
struct Schedules {
    let ac:Mode, battery:Mode
    func choose(external:Bool?,firmwareAC:Bool) -> Mode? {
        guard let external,external==firmwareAC else {return nil}
        let m=external ? ac:battery
        return m.eligible(ac:external) ? m : nil
    }
}
struct Cooling {
    var profile:Mode?
    var factory=[Fan:Curve]()
    var draft=[Fan:Curve]()
    var custom=[Fan:Curve]()
    var loading=false
    var attempted=false
    var ready:Bool {Fan.allCases.allSatisfy{ factory[$0] != nil && draft[$0] != nil }}
    var saved:[Fan:Curve] {factory.merging(custom){_,selected in selected}}
    var changed:Bool {draft != saved}
    mutating func load(_ values:[Fan:Curve]) {
        factory=values.filter{$0.value.valid}
        draft=factory
        for (fan,curve) in custom where factory[fan]?.allows(curve)==true {draft[fan]=curve}
        attempted=true;loading=false
    }
    mutating func edit(_ fan:Fan,_ i:Int,_ n:Int) {
        guard let base=factory[fan] else {return}
        draft[fan]?.edit(i,n,base:base)
    }
    var valid:Bool {
        ready && Fan.allCases.allSatisfy { fan in
            guard let c=draft[fan] else {return false}
            return factory[fan]?.allows(c)==true
        }
    }
}
@MainActor final class Dashboard:ObservableObject {
    @Published var page=SectionPage.home
    @Published var sample=Sample()
    @Published var cpuHistory=[Double]()
    @Published var gpuHistory=[Double]()
    @Published var busy=false
    @Published var notice:String?
    @Published var fan=Fan.cpu
    @Published var cooling=Cooling()
    @Published private(set) var previewChoice:Mode?
    private var drafts=[Mode:Cooling]()
    private var curveGeneration=0
    @Published var boosting=false
    @Published var waiting=false
    @Published var login=false
    @Published var auto:Bool {didSet{ prefs.set(auto,forKey:"autoMode"); if auto {pending=true} }}
    @Published var plugged:Mode {didSet{prefs.set(plugged.rawValue,forKey:"plug");if auto {pending=true}}}
    @Published var unplugged:Mode {didSet{prefs.set(unplugged.rawValue,forKey:"battery");if auto {pending=true}}}
    @Published var restoreLimit:Bool {didSet{ prefs.set(restoreLimit,forKey:"restoreLimit"); if restoreLimit {pendingLimit=true} }}
    @Published var limitChoice:Int {didSet{prefs.set(limitChoice,forKey:"limitChoice");if restoreLimit{pendingLimit=true}}}
    // 模式与充电目标只记录本次会话中成功提交的设置。
    @Published private(set) var acceptedMode:Mode?
    @Published private(set) var acceptedLimit:Int?
    var visible=false
    let currentLimitChoices=[60,80,100]
    private let prefs=UserDefaults.standard
    private var pending=false,pendingLimit=false,reading=false
    private var timer:Timer?
    private var lastRead=Date.distantPast
    private var noticeId=0
    private var powerSource:Bool?
    private var retries=0
    private let queue=DispatchQueue(label:"local.tx6.telemetry",qos:.utility)
    private let sampler=Sampler()
    private let booster=Boost()
    private var observers=[NSObjectProtocol]()
    var s:Sensors {sample.bridge}
    var selectedMode:Mode? {s.mode ?? acceptedMode}
    var selectedLimit:Int? {s.limit ?? acceptedLimit}
    var activeFanMode:Mode? {s.revision>=12 ? selectedMode : s.mode}
    var previewMode:Mode {previewChoice ?? activeFanMode ?? .balanced}
    var curveProfile:Mode? {canPair && s.canMode ? previewMode : activeFanMode}
    var viewingPreset:Bool {curveProfile != nil && curveProfile != activeFanMode}
    var manualCooling:Bool {
        guard let mode=activeFanMode else {return false}
        return !(cooling.profile==mode ? cooling.custom : drafts[mode]?.custom ?? [:]).isEmpty
    }
    var canPair:Bool {s.revision>=12}
    var hasEdits:Bool {canPair ? cooling.changed : cooling.draft[fan] != cooling.saved[fan]}
    var hasBoost:Bool {sample.nv && Boost.compatible && Boost.bundled}
    var bothAC:Bool { sample.ac==true && s.ac }
    var canBoost:Bool {sample.ac==true && hasBoost && !Boost.otherActive}
    var boostInfo:String {
        if Boost.otherActive {return "常驻提频已开启"}
        if !sample.nv || !Boost.compatible {return "当前显卡不可用"}
        if sample.ac != true {return "接通电源后可用"}
        if waiting {return "正在开启…"}
        return boosting ? "断开电源或退出时关闭" : "单次最长 30 分钟"
    }
    init(start:Bool=true) {
        let u=UserDefaults.standard
        auto=u.bool(forKey:"autoMode")
        plugged=Mode(rawValue:u.object(forKey:"plug") as? Int ?? 1) ?? .turbo
        unplugged=u.object(forKey:"battery") as? Int == 0 ? .balanced:.silent
        restoreLimit=u.bool(forKey:"restoreLimit")
        let n=u.integer(forKey:"limitChoice")
        limitChoice=[60,80,100].contains(n) ? n:80
        if !start {return}
        login=SMAppService.mainApp.status == .enabled
        if !ProcessInfo.processInfo.arguments.contains("--resume-session") {
            pending=auto;pendingLimit=restoreLimit
        } else {resuming=true}
        let nc=NSWorkspace.shared.notificationCenter
        for key in [NSWorkspace.willSleepNotification,NSWorkspace.sessionDidResignActiveNotification] {
            observers.append(nc.addObserver(forName:key,object:nil,queue:.main){[weak self] _ in
                MainActor.assumeIsolated {
                    self?.sleeping=true;self?.endBoost()
                    self?.acceptedMode=nil;self?.acceptedLimit=nil
                    self?.clearCooling()
                }
            })
        }
        for key in [NSWorkspace.didWakeNotification,NSWorkspace.sessionDidBecomeActiveNotification] {
            observers.append(nc.addObserver(forName:key,object:nil,queue:.main){[weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else {return}
                    self.sleeping=false; self.pending=self.auto; self.pendingLimit=self.restoreLimit
                    self.lastRead = .distantPast
                }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName:NSApplication.willTerminateNotification,object:nil,queue:.main){[weak self] _ in
            MainActor.assumeIsolated {self?.endBoost()}
        })
        timer=Timer(timeInterval:1,repeats:true){ [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer!,forMode:.common)
        tick(force:true)
    }
    private var sleeping=false,resuming=false
    private var isPreview:Bool {timer == nil}
    func tick(force:Bool=false) {
        guard !isPreview,!sleeping,!busy,!reading else {return}
        let delta=Date().timeIntervalSince(lastRead)
        guard force || visible || boosting || waiting || pending || pendingLimit || (auto && delta>=3.8) else {return}
        if delta>6 {cpuHistory=[];gpuHistory=[]}
        if force { login=SMAppService.mainApp.status == .enabled }
        reading=true
        queue.async { [sampler,weak self] in
            let v=sampler.collect()
            DispatchQueue.main.async { self?.receive(v) }
        }
    }
    private func receive(_ v:Sample) {
        reading=false;lastRead=Date()
        if s.mode != v.bridge.mode || v.ac != sample.ac || !v.bridge.canMode {acceptedMode=nil}
        if v.bridge.limit != nil || !v.bridge.canLimit {acceptedLimit=nil}
        if v.bridge.mode != s.mode || v.ac != sample.ac || !v.bridge.canMode {clearCooling()}
        sample=v
        if let n=v.cpu {cpuHistory=Array((cpuHistory+[n]).suffix(30))}
        if let n=v.gpu {gpuHistory=Array((gpuHistory+[n]).suffix(30))}
        if v.ac != true && (boosting || waiting) {endBoost();message("GPU Boost 已关闭")}
        if let ac=v.ac,ac != powerSource {
            retries=0
            powerSource=ac
            if auto && !resuming {pending=true}
            resuming=false
        }
        guard !busy,!sleeping else {return}
        if retries<3 && ((pending && auto && (!s.canMode || v.ac != s.ac)) || (pendingLimit && restoreLimit && !s.connected)) {
            retries+=1; return
        }
        retries=0
        if pending {
            pending=false
            let action=Schedules(ac:plugged,battery:unplugged).choose(external:v.ac,firmwareAC:s.ac)
            if auto,s.canMode,let action,s.mode != action {setMode(action);return}
            if auto && (!s.canMode || action==nil) {message("自动切换暂停，检查电源连接")}
        }
        if pendingLimit {
            pendingLimit=false
            if restoreLimit,s.canLimit,s.limit != limitChoice {setLimit(limitChoice);return}
        }
        loadCooling()
    }
    func message(_ text:String) {
        notice=text;noticeId+=1;let key=noticeId
        DispatchQueue.main.asyncAfter(deadline:.now()+5){[weak self] in
            guard let self, self.noticeId==key else {return};self.notice=nil
        }
    }
    private func send(_ operation:@escaping () throws ->String,success:@escaping ()->Void={}) {
        guard !busy,!sleeping else {return}
        busy=true
        queue.async {[weak self] in
            let r=Result{try operation()}
            DispatchQueue.main.async {
                guard let self else {return}
                switch r {
                case .success(let text): success();self.message(text)
                case .failure(let error):self.message(error.localizedDescription)
                }
                self.busy=false;self.tick(force:true)
            }
        }
    }
    func setMode(_ m:Mode) {
        guard !busy,!sleeping,s.canMode,m.eligible(ac:bothAC) else {message("接通电源后重试");return}
        clearCooling()
        send({try Bridge.mode(m)},success:{if !self.sleeping {self.acceptedMode=m}})
    }
    func setLimit(_ n:Int) {
        guard !busy,!sleeping,s.canLimit else {message("充电上限不可用");return}
        send({try Bridge.limit(n)},success:{
            if !self.sleeping {self.acceptedLimit=n}
            self.limitChoice=n;self.pendingLimit=false
        })
    }
    func clearCooling() {
        curveGeneration+=1
        drafts.removeAll()
        previewChoice=nil
        cooling=Cooling()
    }
    func preview(_ mode:Mode) {
        guard canPair,s.canMode,previewMode != mode,!busy else {return}
        if let previous=cooling.profile,cooling.attempted {drafts[previous]=cooling}
        curveGeneration+=1
        previewChoice=mode
        cooling=drafts[mode] ?? Cooling()
        loadCooling()
    }
    func loadCooling(retry:Bool=false) {
        guard page == .fans,visible,!busy,!sleeping,!reading,!cooling.loading,
              let mode=curveProfile else {return}
        if cooling.profile != mode {curveGeneration+=1;cooling=Cooling()}
        guard retry || !cooling.attempted else {return}
        let generation=curveGeneration
        cooling.profile=mode;cooling.loading=true
        queue.async { [weak self] in
            var tables=[Fan:Curve]()
            for f in Fan.allCases {tables[f]=try? Bridge.factory(f,mode)}
            let fetched=tables
            DispatchQueue.main.async {
                guard let self,self.curveGeneration==generation else {return}
                guard self.curveProfile==mode else {self.clearCooling();return}
                self.cooling.load(fetched)
            }
        }
    }
    func applyCurve() {
        let plan=cooling, f=fan
        guard let m=activeFanMode,plan.profile==m,bothAC,hasEdits else {message("检查电源与性能模式");return}
        if plan.draft==plan.factory {setMode(m);return}
        if canPair {
            guard plan.valid,let cpu=plan.draft[.cpu],let gpu=plan.draft[.gpu] else {message("风扇曲线不可用");return}
            send({try Bridge.writePair(cpu:cpu,gpu:gpu,mode:m)},success:{
                if !self.sleeping,self.activeFanMode==m {self.cooling.custom=plan.draft}
            })
        } else {
            guard let c=plan.draft[f],plan.factory[f]?.allows(c)==true else {return}
            send({try Bridge.write(c,fan:f,mode:m)},success:{
                if !self.sleeping,self.activeFanMode==m {self.cooling.custom[f]=c}
            })
        }
    }
    func startBoost() {
        guard !waiting,!boosting,canBoost else {return}
        waiting=true
        do {
            try booster.start{[weak self] ok,text in
                self?.waiting=false;self?.boosting=ok;self?.message(text)
            }
        } catch {waiting=false;message(error.localizedDescription)}
    }
    func endBoost() {booster.stop();boosting=false;waiting=false}
    func toggleLogin(_ enabled:Bool) {
        do {
            if enabled {try SMAppService.mainApp.register()} else {try SMAppService.mainApp.unregister()}
            if SMAppService.mainApp.status == .requiresApproval {SMAppService.openSystemSettingsLoginItems()}
        } catch {message("检查系统设置中的登录项权限")}
        login=SMAppService.mainApp.status == .enabled
    }
}
