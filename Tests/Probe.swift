import Foundation
@main struct Check {
    static func main(){
        let c=Sampler()
        _=c.collect()
        Thread.sleep(forTimeInterval:1.05)
        let x=c.collect()
        print("CPU",x.cpu ?? -1,"GPU",x.gpu ?? -1,"VRAM",x.vram ?? -1,"Battery",x.battery ?? -1,"AC",x.ac as Any,"Health",x.health ?? -1,"Cycles",x.cycles ?? -1,"Hz",x.rates,"Bridge",x.bridge.status)
    }
}
