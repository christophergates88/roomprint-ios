import SwiftUI
import SwiftData
import LocalAuthentication

@main
struct RoomprintApp: App {
    @State private var store = ProStore()
    @State private var scans = ScanStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(scans)
        }
        // Demo mode (launch argument -RPDemo, used for screenshots) keeps everything in memory.
        .modelContainer(for: [Home.self, Room.self, Item.self, ItemPhoto.self], inMemory: Demo.isOn)
    }
}

/// Decides between onboarding, the Face ID lock screen and the app itself.
struct RootView: View {
    @AppStorage("didOnboard") private var didOnboard = false
    @AppStorage("lockEnabled") private var lockEnabled = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @State private var locked = true

    private var showOnboarding: Bool {
        Demo.isOn ? Demo.screen.hasPrefix("onboarding") : !didOnboard
    }

    var body: some View {
        Group {
            if showOnboarding {
                OnboardingView { didOnboard = true }
            } else if lockEnabled && locked && !Demo.isOn {
                LockView { locked = false }
            } else {
                HomesView()
            }
        }
        .onAppear {
            if !lockEnabled { locked = false }
            if Demo.isOn { Demo.seed(into: context) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { locked = lockEnabled }
        }
    }
}

struct LockView: View {
    var onUnlock: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(colors: [.rpInk, .rpInkDeep], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            BlueprintGrid(spacing: 22, opacity: 0.05)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                LogoMark(size: 92)
                Text("Roomprint is locked")
                    .font(.title2.weight(.bold))
                Text("Your home records are protected.")
                    .foregroundStyle(Color.rpPaper.opacity(0.7))
                Spacer()
                Button {
                    unlock()
                } label: {
                    Label("Unlock", systemImage: "faceid")
                }
                .buttonStyle(SignalButtonStyle())
                .padding(.horizontal, 32)
                .padding(.bottom, 40)
            }
            .foregroundStyle(Color.rpPaper)
        }
        .onAppear(perform: unlock)
    }

    private func unlock() {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No passcode set on the device, so there is nothing to check against.
            onUnlock()
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock your home records") { success, _ in
            if success {
                DispatchQueue.main.async { onUnlock() }
            }
        }
    }
}
