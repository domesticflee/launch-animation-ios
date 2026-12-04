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
    @State private var showHome = false
    @State private var includeEndWipe = false
    @State private var replayToken = UUID()

    var body: some View {
        ZStack {
            if showHome {
                VStack(spacing: 20) {
                    Text("Launch Animation Complete")
                        .font(.title2.bold())
                        .foregroundColor(Color(red: 0x12 / 255.0, green: 0x18 / 255.0, blue: 0x33 / 255.0))

                    Toggle("Include End Wipe (6.63s–7.13s)", isOn: $includeEndWipe)
                        .padding(.horizontal, 32)

                    Button {
                        replayToken = UUID()
                        withAnimation(.easeInOut(duration: 0.25)) {
                            showHome = false
                        }
                    } label: {
                        Text("Replay Launch Animation")
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(Color(red: 0x12 / 255.0, green: 0x18 / 255.0, blue: 0x33 / 255.0))
                            .clipShape(Capsule())
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(red: 0xF3 / 255.0, green: 0xEC / 255.0, blue: 0xE1 / 255.0).ignoresSafeArea())
                .transition(.opacity)
            } else {
                LaunchAnimationView(includeEndWipe: includeEndWipe) {
                    withAnimation(.easeOut(duration: 0.45)) {
                        showHome = true
                    }
                }
                .id(replayToken)
                .transition(.opacity)
            }
        }
    }
}
