import SwiftUI
import AppKit
@main struct Preview {
    @MainActor static func main() throws {
        _=NSApplication.shared
        let m=Dashboard(start:false)
        let sample=Sampler()
        for _ in 0..<9 {
            m.sample=sample.collect()
            if let x=m.sample.cpu {m.cpuHistory.append(x)}
            if let x=m.sample.gpu {m.gpuHistory.append(x)}
            Thread.sleep(forTimeInterval:0.32)
        }
        let fixture=CommandLine.arguments.contains("--fixture")
        if fixture {
            m.sample.bridge=Sensors([Bridge.abi,0,80,34,32,60,54,1,16,55,123,4400])!
            m.sample.bridge.revision=12
            let c=Curve(t:[30,40,50,60,70,80,90,100],y:[0,10,20,30,40,55,75,100])
            m.cooling.profile = .balanced
            m.cooling.load([.cpu:c,.gpu:c])
            m.cooling.edit(.cpu,3,47)
        }
        let presets=CommandLine.arguments.contains("--presets")
        if presets {
            m.sample.bridge.mode=nil
            m.cooling.draft=m.cooling.factory
        }
        for (i,page) in SectionPage.allCases.enumerated(){
            m.page=page
            let r=ImageRenderer(content:Panel(m:m))
            r.scale=1.5
            guard let image=r.cgImage else {throw Note("No render available")}
            let rep=NSBitmapImageRep(cgImage:image)
            let prefix=presets ? "presets" : (fixture ? "fixture" : "page")
            try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"Build/\(prefix)\(i).png"))
            print(page.rawValue,rep.pixelsWide,rep.pixelsHigh)
        }
    }
}
