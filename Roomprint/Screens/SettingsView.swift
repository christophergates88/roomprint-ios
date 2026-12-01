import SwiftUI
import LocalAuthentication

struct SettingsView: View {
    @Environment(ProStore.self) private var store
    @Environment(ScanStore.self) private var scans
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lockEnabled") private var lockEnabled = false
    @AppStorage("rp.remindersOn") private var remindersOn = false
    @State private var showPaywall = false
    @State private var showScanCredits = false
    @State private var lockError: String?

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if store.isPro {
                        HStack {
                            LogoMark(size: 36)
                            VStack(alignment: .leading) {
                                Text("Roomprint Pro").font(.headline)
                                Text("Unlocked. Thank you!").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.rpProof)
                        }
                    } else {
                        Button {
                            showPaywall = true
                        } label: {
                            HStack {
                                LogoMark(size: 36)
                                VStack(alignment: .leading) {
                                    Text("Upgrade to Pro").font(.headline).foregroundStyle(Color.primary)
                                    Text("Unlimited homes and items").font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                        }
                    }
                }

                Section {
                    Button {
                        showScanCredits = true
                    } label: {
                        HStack {
                            Label("Room scans", systemImage: "video.badge.waveform.fill")
                                .foregroundStyle(Color.primary)
                            Spacer()
                            Text(scans.balanceLine)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                    }
                    Toggle(isOn: Binding(
                        get: { scans.aiConsent },
                        set: { scans.setAIConsent($0) }
                    )) {
                        Label("Allow AI room scans", systemImage: "sparkles")
                    }
                } header: {
                    Text("Room scans")
                } footer: {
                    Text("A room scan sends still frames from your video, label text and the room's name to Roomprint's scan service, which uses Anthropic's Claude AI to list the items. Roomprint doesn't keep the frames; Anthropic doesn't train on them and deletes them within 30 days. Turn this off and Roomprint asks again before the next scan.")
                }

                Section {
                    Toggle(isOn: Binding(
                        get: { remindersOn },
                        set: { setReminders($0) }
                    )) {
                        Label("Remind me twice a year", systemImage: "bell.badge")
                    }
                } header: {
                    Text("Keep it current")
                } footer: {
                    Text("A record goes stale as you buy things. Roomprint can nudge you every six months to add what's new.")
                }

                Section {
                    Toggle(isOn: Binding(
                        get: { lockEnabled },
                        set: { setLock($0) }
                    )) {
                        Label("Lock with Face ID", systemImage: "faceid")
                    }
                } header: {
                    Text("Privacy")
                } footer: {
                    Text("Your records stay on this iPhone and are included in your regular iPhone backup. Only room scans send anything off the phone, and only after you allow it.")
                }

                Section {
                    Link(destination: AppConfig.supportURL) {
                        Label("Help and questions", systemImage: "questionmark.circle")
                    }
                    if let mail = URL(string: "mailto:\(AppConfig.supportEmail)?subject=Roomprint%20help") {
                        Link(destination: mail) {
                            Label("Email support", systemImage: "envelope")
                        }
                    }
                    Link(destination: AppConfig.privacyURL) {
                        Label("Privacy policy", systemImage: "hand.raised")
                    }
                    Link(destination: AppConfig.termsURL) {
                        Label("Terms of use", systemImage: "doc.text")
                    }
                } header: {
                    Text("Support")
                }

                Section {
                    Button("Restore purchase") {
                        Task { await store.restore() }
                    }
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(appVersion).foregroundStyle(.secondary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.rpGround.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(isPresented: $showScanCredits) { ScanCreditsView() }
            .alert("Face ID", isPresented: Binding(get: { lockError != nil }, set: { if !$0 { lockError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(lockError ?? "")
            }
            .alert("Roomprint Pro", isPresented: Binding(
                get: { store.message != nil && !showPaywall },
                set: { if !$0 { store.message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.message ?? "")
            }
        }
    }

    private func setReminders(_ on: Bool) {
        Task { remindersOn = await Reminders.set(on) }
    }

    private func setLock(_ on: Bool) {
        guard on else {
            lockEnabled = false
            return
        }
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            lockEnabled = true
        } else {
            lockError = "Set up a passcode or Face ID on your iPhone first."
        }
    }
}

struct PaywallView: View {
    @Environment(ProStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 14) {
                        LogoMark(size: 72)
                        SpecLabel("Roomprint Pro", color: Color.rpPaper.opacity(0.65))
                        Text("Every home you'll\never need to record.")
                            .font(.title.weight(.bold))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("One purchase. Yours for good. No subscription.")
                            .font(.subheadline)
                            .foregroundStyle(Color.rpPaper.opacity(0.75))
                    }
                    .padding(.vertical, 28)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity)
                    .inkSurface()

                    VStack(alignment: .leading, spacing: 18) {
                        benefit("house.and.flag.fill", "Unlimited homes",
                                "Record a rental, a lake house or a parent's home.")
                        benefit("infinity", "Unlimited items",
                                "No cap on what you record.")
                        benefit("lock.doc.fill", "Password-protected PDFs",
                                "Lock your record before you share it.")
                        benefit("tablecells", "Spreadsheet export",
                                "Open every item in Numbers or Excel.")
                    }
                    .card(padding: 20)

                    Text("Free includes 1 home and up to \(AppConfig.freeItemLimit) items. Room scans are bought separately.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(18)
            }
            .background(Color.rpGround.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Button {
                        Task { await store.buy() }
                    } label: {
                        Group {
                            if store.purchasing {
                                ProgressView().tint(.white)
                            } else if let product = store.product {
                                Text("Unlock for \(product.displayPrice)")
                            } else {
                                Text("Unlock Pro")
                            }
                        }
                    }
                    .buttonStyle(SignalButtonStyle())
                    .disabled(store.purchasing)

                    Button("Restore purchase") {
                        Task { await store.restore() }
                    }
                    .font(.footnote.weight(.semibold))

                    HStack(spacing: 14) {
                        Link("Privacy policy", destination: AppConfig.privacyURL)
                        Link("Terms of use", destination: AppConfig.termsURL)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 8)
                .background(Color.rpGround.opacity(0.94))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not now") { dismiss() }
                }
            }
            .onChange(of: store.isPro) { _, unlocked in
                if unlocked {
                    Haptics.success()
                    dismiss()
                }
            }
            .alert("Roomprint Pro", isPresented: Binding(
                get: { store.message != nil },
                set: { if !$0 { store.message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.message ?? "")
            }
        }
    }

    private func benefit(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(Color.accentColor)
                .frame(width: 40, height: 40)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
