import SwiftUI

@main
struct ipad_orderApp: App {
    private let container = DependencyContainer.live()

    var body: some Scene {
        WindowGroup {
            ContentView(container: container)
        }
    }
}
