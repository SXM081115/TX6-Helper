import SwiftUI
import AppKit
@main struct Logo {
    @MainActor static func main() throws {
        let v=ZStack{
            RoundedRectangle(cornerRadius:180,style:.continuous)
                .fill(LinearGradient(colors:[Color(red:0.18,green:0.23,blue:0.29),Ink.bg],startPoint:.topLeading,endPoint:.bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius:180,style:.continuous).strokeBorder(.white.opacity(0.2),lineWidth:5))
                .frame(width:832,height:832).shadow(color:.black.opacity(0.26),radius:16,y:15)
            BoltMark().fill(LinearGradient(colors:[Ink.green,Ink.blue],startPoint:.topLeading,endPoint:.bottomTrailing))
                .frame(width:540,height:520).offset(x:32,y:4)
        }.frame(width:1024,height:1024)
        for n in [16,32,128,256,512] {
            for scale in [1,2] {
                let r=ImageRenderer(content:v)
                r.scale=Double(n*scale)/1024.0
                guard let image=r.cgImage else {throw Note("图标渲染失败")}
                let data=NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!
                try data.write(to:URL(fileURLWithPath:"Build/Logo.iconset/icon_\(n)x\(n)"+(scale==2 ? "@2x":"")+".png"))
            }
        }
    }
}
