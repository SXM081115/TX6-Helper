import Foundation
import IOKit
import Darwin
import CoreGraphics

enum Mode:Int, CaseIterable, Identifiable {
    case silent=2, balanced=0, turbo=1
    var id:Int { rawValue }
    var name:String { switch self { case .silent: return "静音"; case .balanced: return "平衡"; case .turbo: return "增强" } }
    var symbol:String { switch self {case .silent:return "leaf";case .balanced:return "dial.medium";case .turbo:return "bolt.fill"} }
    func eligible(ac:Bool?) -> Bool { self != .turbo || ac == true }
}
enum Fan:Int,CaseIterable,Identifiable {
    case cpu,gpu
    var name:String { self == .cpu ? "CPU" : "GPU" }
    var id:Int { rawValue }
}
struct Curve:Equatable {
    var t:[Int]
    var y:[Int]
    var valid:Bool {
        t.count==8 && y.count==8 && t.allSatisfy{(10...110).contains($0)} &&
        y.allSatisfy{(0...100).contains($0)} && y[7]>=30 &&
        (1..<8).allSatisfy{t[$0]>t[$0-1] && y[$0]>=y[$0-1]}
    }
    func allows(_ c:Curve) -> Bool { valid && c.valid && c.t==t && zip(c.y,y).allSatisfy{ $0 >= $1 } }
    mutating func edit(_ i:Int,_ n:Int,base:Curve) {
        guard (0..<8).contains(i), base.t == t else { return }
        y[i]=max(base.y[i],min(100,n))
        for j in 0..<i { y[j]=min(y[i],y[j]) }
        for j in (i+1)..<8 { y[j]=max(y[i],y[j]) }
    }
    var packed:[UInt64] {
        [t,y].map{ row in row.enumerated().reduce(0){ $0 | UInt64($1.element)<<($1.offset*8) } }
    }
    static func unpack(_ a:[UInt64])->Curve? {
        guard a.count==2 else {return nil}
        func bytes(_ n:UInt64)->[Int] { (0..<8).map{Int((n>>($0*8)) & 255)} }
        let c=Curve(t:bytes(a[0]),y:bytes(a[1]))
        return c.valid ? c : nil
    }
}
struct PowerSample {
    let exponent:Int, count:UInt32, ns:UInt64
    func watts(from older:Self?) -> Double? {
        guard let p=older, p.exponent==exponent,(1...30).contains(exponent),ns>p.ns else {return nil}
        let seconds=Double(ns-p.ns)/1e9
        guard (0.25...12).contains(seconds) else {return nil}
        let w=Double(count &- p.count) / Double(1<<exponent) / seconds
        return (0.01...250).contains(w) ? w : nil
    }
}
struct Sensors {
    var mode:Mode?, limit:Int?, cpuFan:Int?,gpuFan:Int?,cpuTemp:Int?,gpuTemp:Int?
    var power:PowerSample?, watts:Double?, mhz:Int?
    var ac=false, connected=false, status="正在连接…"
    var canLimit=false,canMode=false
    var revision=0
    func modeText(_ selected:Mode?)->String {
        (mode ?? selected)?.name ?? (canMode ? "选择模式" : "不可用")
    }
    func limitText(_ selected:Int?)->String {
        (limit ?? selected).map{ "\($0)%" } ?? (canLimit ? "选择上限" : "不可用")
    }
    init() {}
    init?(_ a:[UInt64]) {
        guard a.count==12,a[0]==Bridge.abi else {return nil}
        func number(_ i:Int,_ r:ClosedRange<Int>) -> Int? {
            guard let n=Int(exactly:a[i]),r.contains(n) else {return nil}; return n
        }
        mode=number(1,0...2).flatMap(Mode.init)
        canMode=mode != nil || a[1]==3
        canLimit=number(2,0...100) != nil
        limit=number(2,40...100)
        cpuFan=number(3,0...120).map{$0*100};gpuFan=number(4,0...120).map{$0*100}
        cpuTemp=number(5,1...115);gpuTemp=number(6,1...115)
        ac=a[7]==1
        if let x=number(8,1...30),let n=UInt32(exactly:a[9]) { power=PowerSample(exponent:x,count:n,ns:a[10]) }
        mhz=number(11,200...5600)
        connected=true; status="已连接"
    }
}
struct Note:LocalizedError {
    var text:String
    init(_ value:String) {text=value}
    var errorDescription:String? {text}
}
enum Bridge {
    static let abi:UInt64=0x54583601
    private static func request(_ op:UInt32,_ extra:[UInt64]=[]) throws ->[UInt64] {
        let dev=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("TX6Bridge"))
        guard dev != 0 else {throw Note("监测模式")}
        defer {IOObjectRelease(dev)}
        var port:io_connect_t=0
        let kr=IOServiceOpen(dev,mach_task_self_,0,&port)
        guard kr==KERN_SUCCESS else {throw Note(String(format:"无法连接设备（%08x）",kr))}
        defer {IOServiceClose(port)}
        let args=[abi]+extra
        let expected:UInt32=op==0 ? 12:2
        var n=expected, output=[UInt64](repeating:0,count:Int(expected))
        var ret=KERN_FAILURE
        for attempt in 0..<5 {
            n=expected
            ret=IOConnectCallScalarMethod(port,op,args,UInt32(args.count),&output,&n)
            if ret != kIOReturnBusy || attempt==4 {break}
            Thread.sleep(forTimeInterval:0.25)
        }
        guard ret==KERN_SUCCESS && n==expected else {
            switch ret {
            case kIOReturnNotPermitted: throw Note("检查电源和风扇设置后重试")
            case kIOReturnBusy: throw Note("设备繁忙，稍后重试")
            case kIOReturnUnsupported: throw Note("设备不支持此功能")
            case kIOReturnIOError: throw Note("设置失败，检查电源后重试")
            default: throw Note(String(format:"操作失败（%08x）",ret))
            }
        }
        return output
    }
    static func read() throws -> Sensors {
        guard var s=Sensors(try request(0)) else { throw Note("驱动版本不匹配") }
        let dev=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("TX6Bridge"))
        if dev != 0 {
            defer {IOObjectRelease(dev)}
            let rev=IORegistryEntryCreateCFProperty(dev,"TX6Revision" as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? NSNumber
            s.revision=rev?.intValue ?? 10
        }
        return s
    }
    static func mode(_ mode:Mode) throws -> String {
        try modeResponse(mode,request(1,[UInt64(mode.rawValue)]))
    }
    static func modeResponse(_ mode:Mode,_ a:[UInt64]) throws -> String {
        guard a.count==2,a[0]==1,a[1]==3 || a[1]==UInt64(mode.rawValue) else {throw Note("性能模式设置失败")}
        return "已选择"+mode.name+"模式"
    }
    static func limit(_ n:Int) throws -> String {
        guard [60,80,100].contains(n) else {throw Note("充电上限无效")}
        return try limitResponse(n,request(2,[UInt64(n)]))
    }
    static func limitResponse(_ n:Int,_ a:[UInt64]) throws -> String {
        guard [60,80,100].contains(n),a.count==2,a[0]==1,
              !(40...100).contains(a[1]) || a[1]==UInt64(n) else {throw Note("充电上限设置失败")}
        return "充电上限已设为 \(n)%"
    }
    static func factory(_ f:Fan,_ m:Mode) throws -> Curve {
        guard let c=Curve.unpack(try request(3,[UInt64(m.rawValue),UInt64(f.rawValue)])) else {throw Note("原厂曲线无效")};return c
    }
    static func write(_ c:Curve,fan:Fan,mode:Mode) throws -> String {
        guard c.valid else {throw Note("曲线无效")}
        let a=try request(4,[UInt64(mode.rawValue),UInt64(fan.rawValue)]+c.packed)
        guard a[0]==1,a[1]==UInt64(mode.rawValue) else {throw Note("风扇曲线设置失败")}
        return "\(fan.name) 风扇曲线已应用"
    }
    static func writePair(cpu:Curve,gpu:Curve,mode:Mode) throws -> String {
        guard cpu.valid,gpu.valid else {throw Note("风扇曲线无效")}
        let a=try request(5,[UInt64(mode.rawValue)]+cpu.packed+gpu.packed)
        guard a[0]==1,a[1]==UInt64(mode.rawValue) else {throw Note("风扇曲线设置失败")}
        return "自定义曲线已应用"
    }
}
struct Sample {
    var cpu:Double?,gpu:Double?,vram:Int?,battery:Int?,ac:Bool?,health:Int?,cycles:Int?
    var rates=[String]()
    var bridge=Sensors()
    var nv=false
    var gpuName="", memoryMB:Int?
    var charging:Bool?
}
// 采样器的 CPU 时间片和能量差值只在同一串行队列中更新。
final class Sampler: @unchecked Sendable {
    private var prev:[UInt32]?
    private var lastPower:PowerSample?
    private var host=mach_host_self()
    deinit {mach_port_deallocate(mach_task_self_,host)}
    private func load() -> Double? {
        var x=host_cpu_load_info()
        var n=mach_msg_type_number_t(MemoryLayout.size(ofValue:x)/4)
        let kr=withUnsafeMutablePointer(to:&x){ ptr in
            ptr.withMemoryRebound(to:integer_t.self,capacity:4) {host_statistics(host,HOST_CPU_LOAD_INFO,$0,&n)}
        }
        guard kr==KERN_SUCCESS else {return nil}
        let r=x.cpu_ticks, now=[r.0,r.1,r.2,r.3]
        defer { prev=now }
        guard let prev else {return nil}
        let diff=zip(now,prev).map{Double($0 &- $1)}, total=diff.reduce(0,+)
        return total>0 ? 100*(total-diff[2])/total : nil
    }
    private func property(_ dev:io_object_t,_ key:String) -> Any? {
        IORegistryEntryCreateCFProperty(dev,key as CFString,kCFAllocatorDefault,0)?.takeRetainedValue()
    }
    private func rates()->[String] {
        var ids=[CGDirectDisplayID](repeating:0,count:16)
        var count:UInt32=0
        let ok=CGGetActiveDisplayList(UInt32(ids.count),&ids,&count) == .success
        let active=ok ? Array(ids.prefix(Int(count))) : []
        var result=[String]()
        for id in active {
            guard let hz=CGDisplayCopyDisplayMode(id)?.refreshRate,hz>1,hz<1000 else {continue}
            let label=CGDisplayIsBuiltin(id) != 0 ? "内屏" : "显示器"
            result.append("\(label) \(Int(hz.rounded())) Hz")
        }
        // 部分显卡驱动只在帧缓冲区提供实时像素时钟。
        var it:io_iterator_t=0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("NVRMNVDAFramebuffer"),&it)==KERN_SUCCESS else {return result}
        defer {IOObjectRelease(it)}
        var frames=[String]()
        while true {
            let d=IOIteratorNext(it); if d==0 {break}; defer{IOObjectRelease(d)}
            guard let clock=property(d,"IOFBCurrentPixelClock") as? NSNumber,
                  let pix=property(d,"IOFBCurrentPixelCountReal") as? NSNumber,pix.doubleValue>0 else {continue}
            let hz=clock.doubleValue/pix.doubleValue
            guard hz>1 && hz<1000 else {continue}
            var disp:io_iterator_t=0
            var name="显示器"
            if IORegistryEntryCreateIterator(d,kIOServicePlane,IOOptionBits(kIORegistryIterateRecursively),&disp)==KERN_SUCCESS {
                defer{IOObjectRelease(disp)}
                while true {
                    let c=IOIteratorNext(disp);if c==0 {break};defer{IOObjectRelease(c)}
                    if let edid=property(c,"IODisplayEDID") as? Data,edid.count>=128 {
                        name=HardwareName.display(edid,active:active);break
                    }
                }
            }
            frames.append("\(name) \(Int(hz.rounded())) Hz")
        }
        return frames.count>=result.count ? frames.sorted() : result
    }
    private func graphics(_ s:inout Sample) {
        let gpu=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("IOAccelerator"))
        guard gpu != 0 else {return}
        defer {IOObjectRelease(gpu)}
        s.nv=IOObjectConformsTo(gpu,"NVAccel") != 0
        if let stats=property(gpu,"PerformanceStatistics") as? [String:Any] {
            let load=stats["GPU Core Utilization %"] ?? stats["Device Utilization %"]
            if let v=load as? NSNumber,(0...100).contains(v.doubleValue) {s.gpu=v.doubleValue}
            if let n=stats["GPU Memory Utilization %"] as? NSNumber,(0...100).contains(n.intValue) {s.vram=n.intValue}
        }
        var parent:io_registry_entry_t=0
        let found=IORegistryEntryGetParentEntry(gpu,kIOServicePlane,&parent)==KERN_SUCCESS
        defer {if found {IOObjectRelease(parent)}}
        let device=found ? parent : gpu
        let model=property(device,"model") ?? property(gpu,"model")
        let name=(model as? Data).flatMap{String(data:$0,encoding:.utf8)} ?? (model as? String) ?? ""
        s.gpuName=HardwareName.graphics(name)
        s.memoryMB=(property(device,"VRAM,totalMB") as? NSNumber)?.intValue
    }
    func collect()->Sample {
        var s=Sample()
        s.cpu=load()
        graphics(&s)
        s.rates=rates()
        let b=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("AppleSmartBattery"))
        if b != 0 {
            defer{IOObjectRelease(b)}
            func value(_ key:String)->Double? {(property(b,key) as? NSNumber)?.doubleValue}
            s.ac=(property(b,"ExternalConnected") as? NSNumber)?.boolValue
            s.charging=(property(b,"IsCharging") as? NSNumber)?.boolValue
            if let max=value("MaxCapacity"),max>0 {
                if let v=value("CurrentCapacity") {s.battery=min(100,Int((100*v/max).rounded()))}
                if let d=value("DesignCapacity"),d>0 {
                    let full=value("AppleRawMaxCapacity") ?? max
                    let health=Int((100*full/d).rounded())
                    if (1...120).contains(health) {s.health=health}
                }
            }
            s.cycles=(property(b,"CycleCount") as? NSNumber)?.intValue
        }
        do {s.bridge=try Bridge.read();s.bridge.watts=s.bridge.power?.watts(from:lastPower)}
        catch {s.bridge.status=error.localizedDescription}
        lastPower=s.bridge.power
        return s
    }
}

enum HardwareName {
    private static func count(_ key:String)->Int {
        var value:Int32=0,size=MemoryLayout<Int32>.size
        return sysctlbyname(key,&value,&size,nil,0)==0 ? Int(value):0
    }
    static let cores:String = {
        let p=count("hw.physicalcpu"),l=ProcessInfo.processInfo.processorCount
        return p>0 ? "\(p) 核 · \(l) 线程" : "\(l) 线程"
    }()
    static let cpu:String = {
        var data=[CChar](repeating:0,count:256),length=data.count
        guard sysctlbyname("machdep.cpu.brand_string",&data,&length,nil,0)==0 else {return ""}
        return processor(String(cString:data))
    }()
    static func processor(_ raw:String)->String {
        var s=raw.components(separatedBy:" with ")[0].components(separatedBy:" @ ")[0]
        for (old,new) in [("AMD Ryzen ","R"),("Intel(R) Core(TM) ",""),("AMD ",""),(" Processor",""),(" CPU","")] {
            s=s.replacingOccurrences(of:old,with:new)
        }
        return s.trimmingCharacters(in:.whitespacesAndNewlines)
    }
    static func graphics(_ raw:String)->String {
        var s=raw.trimmingCharacters(in:.controlCharacters)
        for token in ["NVIDIA ","GeForce ","AMD "," Laptop GPU"," Graphics Device","(TM)"] {
            s=s.replacingOccurrences(of:token,with:"")
        }
        return s.trimmingCharacters(in:.whitespacesAndNewlines)
    }
    static func display(_ edid:Data,active:[CGDirectDisplayID])->String {
        guard edid.count>=128 else {return "显示器"}
        let vendor=UInt32(edid[8])<<8 | UInt32(edid[9])
        let product=UInt32(edid[11])<<8 | UInt32(edid[10])
        let match=active.first{ CGDisplayVendorNumber($0)==vendor && CGDisplayModelNumber($0)==product }
        if let id=match,CGDisplayIsBuiltin(id) != 0 {return "内屏"}
        for i in stride(from:54,to:126,by:18) where edid[i]==0 && edid[i+1]==0 && edid[i+3]==0xfc {
            let bytes=edid[(i+5)..<(i+18)].prefix{(32...126).contains($0)}
            let name=String(decoding:bytes,as:UTF8.self).trimmingCharacters(in:.whitespaces)
            if !name.isEmpty {return name}
        }
        return "显示器"
    }
}
