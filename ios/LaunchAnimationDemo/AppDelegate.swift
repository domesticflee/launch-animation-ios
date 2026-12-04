import SwiftUI
import UIKit

@objc(AppDelegate)
class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }
}

struct DemoRootView: View {
    @State private var finished = false
    @State private var replayToken = UUID()

    var body: some View {
        ZStack(alignment: .bottom) {
            LaunchAnimationView(includeEndWipe: true) {
                withAnimation(.easeOut(duration: 0.35)) {
                    finished = true
                }
            }
            .id(replayToken)

            if finished {
                Button {
                    finished = false
                    replayToken = UUID()
                } label: {
                    Text("重播启动动画")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Color(red: 0xF3 / 255.0, green: 0xEC / 255.0, blue: 0xE1 / 255.0))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.14))
                        .clipShape(Capsule())
                }
                .padding(.bottom, 44)
                .transition(.opacity)
            }
        }
    }
}
