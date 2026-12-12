import Foundation
import CryptoKit

@MainActor final class Boost {
    static let digest="7dd80566a00f945d4b3224564865956a04e26f254fd806eac8fec42853718c07"
    static func executables() throws -> (URL,URL) {
        guard let root=Bundle.main.executableURL?.deletingLastPathComponent() else {throw Note("找不到应用组件")}
        let nv=root.appendingPathComponent("nvmtl-boost"), host=root.appendingPathComponent("TXBoostHost")
        let fm=FileManager.default
        guard fm.isExecutableFile(atPath:host.path), fm.isExecutableFile(atPath:nv.path),
              let data=try? Data(contentsOf:nv),SHA256.hash(data:data).map({String(format:"%02x",$0)}).joined()==digest else {
            throw Note("GPU Boost 组件不可用")
        }
        return (nv,host)
    }
    static var bundled:Bool {Bundle.main.url(forAuxiliaryExecutable:"nvmtl-boost") != nil}
    static var compatible:Bool {
        let s=try? String(contentsOfFile:"/Library/NullMoth/driver-version",encoding:.utf8)
        return s?.trimmingCharacters(in:.whitespacesAndNewlines)=="3.4.1"
    }
    static var otherActive:Bool {
        let config=try? String(contentsOfFile:"/Library/NullMoth/gpuboost",encoding:.utf8)
        return config?.trimmingCharacters(in:.whitespacesAndNewlines)=="gpuboost=1"
    }
    private var process:Process?
    private var channel:Pipe?
    private var messages=""
    func start(_ result:@escaping (Bool,String)->Void) throws {
        guard process==nil, Self.compatible, !Self.otherActive else {throw Note("GPU Boost 暂不可用")}
        let (nv,host)=try Self.executables()
        let p=Process(), control=Pipe(), err=Pipe()
        p.executableURL=host; p.arguments=[nv.path]
        p.standardInput=control; p.standardError=err; p.standardOutput=FileHandle.nullDevice
        messages=""
        err.fileHandleForReading.readabilityHandler={ [weak self,weak p] h in
            let data=h.availableData
            if data.isEmpty { h.readabilityHandler=nil; return }
            let line=String(decoding:data,as:UTF8.self)
            Task { @MainActor in
                guard let self,let p,self.process===p else {return}
                self.messages=String((self.messages+line).suffix(4096))
                if self.messages.contains("nvmtl-boost: hold -> 0x0\n") {result(true,"GPU Boost 已开启 · 30 分钟")}
            }
        }
        p.terminationHandler={ [weak self] proc in
            Task { @MainActor in
                guard let self,self.process===proc else {return}
                self.channel=nil;self.process=nil
                result(false,proc.terminationStatus==0 ? "GPU Boost 已关闭" : "GPU Boost 启动失败")
            }
        }
        try p.run(); process=p;channel=control
        DispatchQueue.main.asyncAfter(deadline:.now()+5){ [weak self,weak p] in
            guard let self,let p,self.process===p,!self.messages.contains("nvmtl-boost: hold -> 0x0\n") else {return}
            self.stop();result(false,"GPU Boost 启动超时")
        }
    }
    func stop() {
        try? channel?.fileHandleForWriting.close()
        channel=nil;process=nil
    }
}
