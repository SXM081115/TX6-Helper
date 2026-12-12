import Foundation

@main struct Check {
    static func curves() {
        let smooth=Curve(t:[30,40,50,60,70,80,90,100],y:[0,10,20,30,40,55,75,100])
        let steep=Curve(t:[32,42,52,62,72,82,92,102],y:[5,10,15,40,55,70,80,95])
        for b in [smooth,steep] {
            precondition(b.valid && b.allows(b) && Curve.unpack(b.packed)==b)
            for j in 0..<8 {
                for n in -2...103 {
                    var c=b;c.edit(j,n,base:b)
                    precondition(b.allows(c))
                }
            }
        }
        var state=Cooling()
        precondition(!state.ready && !state.valid && !state.changed)
        state.load([.cpu:smooth])
        precondition(!state.ready && !state.valid)
        state.load([.cpu:smooth,.gpu:steep])
        precondition(state.ready && state.valid && !state.changed)
        state.edit(.cpu,4,90)
        precondition(state.changed && state.valid && state.draft[.gpu]==steep)
        state.custom=state.draft
        precondition(!state.changed)
        state.edit(.gpu,5,95)
        precondition(state.changed && state.valid && state.draft[.cpu]==state.custom[.cpu])
        state.draft=state.custom
        precondition(!state.changed)
        state.draft[.gpu]?.y[6]=0
        precondition(!state.valid)
        precondition(Curve.unpack([0,0])==nil && Curve.unpack([])==nil)
    }
    static func sensors() {
        let a:UInt64=0xffffffff
        let v=Sensors([Bridge.abi,1,80,48,44,67,55,1,16,55,123,5000])!
        precondition(v.mode == .turbo && v.cpuFan==4800 && v.gpuFan==4400 && v.canLimit && v.limit==80 && v.mhz==5000)
        let empty=Sensors([Bridge.abi,a,a,a,a,a,a,0,a,a,a,a])!
        precondition(!empty.canMode && !empty.canLimit && empty.mhz==nil && empty.power==nil)
        let legacy=Sensors([Bridge.abi,a,0,37,40,76,a,1,16,55,123,4400])!
        precondition(!legacy.canMode && legacy.canLimit && legacy.limit==nil)
        let caps=Sensors([Bridge.abi,3,0,37,40,76,a,1,16,55,123,4400])!
        precondition(caps.canMode && caps.mode==nil && caps.canLimit && caps.limit==nil)
        precondition(caps.modeText(.turbo)=="增强" && caps.limitText(80)=="80%")
        precondition(caps.limitText(nil)=="选择上限" && caps.modeText(nil)=="选择模式")
        precondition(v.modeText(.silent)=="增强" && v.limitText(60)=="80%")
        precondition((try? Bridge.modeResponse(.balanced,[1,3]))=="已选择平衡模式")
        precondition((try? Bridge.modeResponse(.balanced,[1,0]))=="已选择平衡模式")
        precondition((try? Bridge.modeResponse(.balanced,[1,1]))==nil)
        precondition((try? Bridge.modeResponse(.balanced,[0,3]))==nil)
        precondition((try? Bridge.limitResponse(80,[1,0]))=="充电上限已设为 80%")
        precondition((try? Bridge.limitResponse(80,[0,0]))==nil)
        precondition((try? Bridge.limitResponse(80,[1,60]))==nil)
        precondition((try? Bridge.limitResponse(80,[1,80]))=="充电上限已设为 80%")
        precondition(Sensors([0])==nil)
    }
    @MainActor static func previewSwitching() {
        let m=Dashboard(start:false)
        m.sample.bridge=Sensors([Bridge.abi,0,80,48,44,67,55,1,16,55,123,5000])!
        m.sample.bridge.revision=12
        let c=Curve(t:[30,40,50,60,70,80,90,100],y:[0,10,20,30,40,55,75,100])
        m.cooling.profile = .balanced
        m.cooling.load([.cpu:c,.gpu:c])
        m.cooling.edit(.cpu,3,49)
        m.preview(.turbo)
        precondition(m.viewingPreset && m.activeFanMode == .balanced && m.curveProfile == .turbo)
        m.preview(.balanced)
        precondition(!m.viewingPreset && m.cooling.draft[.cpu]?.y[3]==49 && m.hasEdits)
        m.clearCooling()
        m.sample.bridge.mode=nil
        precondition(m.viewingPreset && m.activeFanMode==nil)
        m.sample.bridge.revision=11
        precondition(m.curveProfile==nil)
    }
    @MainActor static func main(){
        previewSwitching()
        curves();sensors()
        precondition(HardwareName.processor("AMD Ryzen 7 7840HS with Radeon Graphics ")=="R7 7840HS")
        precondition(HardwareName.processor("Intel(R) Core(TM) i7-12700H CPU @ 2.3GHz")=="i7-12700H")
        precondition(HardwareName.graphics("NVIDIA GeForce RTX 4060 Laptop GPU\0")=="RTX 4060")
        let before=PowerSample(exponent:16,count:UInt32.max-65535,ns:50)
        let after=PowerSample(exponent:16,count:54*65536,ns:1000000050)
        precondition(after.watts(from:before)==55 && before.watts(from:after)==nil)
        let s=Schedules(ac:.turbo,battery:.silent)
        precondition(s.choose(external:true,firmwareAC:true) == .turbo)
        precondition(s.choose(external:false,firmwareAC:false) == .silent)
        precondition(s.choose(external:false,firmwareAC:true) == nil)
        precondition(s.choose(external:nil,firmwareAC:true) == nil)
        precondition(Schedules(ac:.turbo,battery:.turbo).choose(external:false,firmwareAC:false)==nil)
        print("PASS: Swift WMI protocol, thermal curves, energy wraparound, automation interlocks")
    }
}
