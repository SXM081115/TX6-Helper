import SwiftUI
@main struct HelperApp:App {
    @StateObject private var dashboard=Dashboard()
    var body:some Scene {
        MenuBarExtra {
            Panel(m:dashboard)
        } label:{
            Image(systemName:dashboard.boosting ? "bolt.circle.fill":"gauge.with.dots.needle.50percent")
            Text("TX")
        }.menuBarExtraStyle(.window)
    }
}
