import SwiftUI

/// Three pages on ink: film a room, know you're covered, ready when you need it.
struct OnboardingView: View {
    var onDone: () -> Void
    @State private var page = Demo.isOn ? Demo.onboardingPage : 0

    private struct Page {
        let eyebrow: String
        let title: String
        let body: String
    }

    private let pages: [Page] = [
        Page(eyebrow: "Film a room",
             title: "Film a room.\nGet the list.",
             body: "Walk slowly through a room with your camera. Roomprint lists what's in it, with brands and replacement values. You approve every item."),
        Page(eyebrow: "Claim Readiness",
             title: "Know your record\nwill hold up.",
             body: "One score shows how ready you are for a claim, and the next step that raises it: the room you haven't filmed, the serial worth snapping."),
        Page(eyebrow: "Private by design",
             title: "Ready the day\nyou need it.",
             body: "A clean, claim-ready PDF of everything you own, room by room. Your record stays on your iPhone until you share it.")
    ]

    var body: some View {
        ZStack {
            LinearGradient(colors: [.rpInk, .rpInkDeep], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            BlueprintGrid(spacing: 22, opacity: 0.05)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 8) {
                        LogoMark(size: 28)
                        Text("Roomprint")
                            .font(.headline)
                    }
                    Spacer()
                    if page < pages.count - 1 {
                        Button("Skip", action: onDone)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.rpPaper.opacity(0.7))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)

                TabView(selection: $page) {
                    ForEach(pages.indices, id: \.self) { index in
                        pageView(index)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                HStack(spacing: 7) {
                    ForEach(pages.indices, id: \.self) { index in
                        Capsule()
                            .fill(Color.rpPaper.opacity(index == page ? 0.95 : 0.25))
                            .frame(width: index == page ? 22 : 7, height: 7)
                    }
                }
                .animation(.snappy, value: page)
                .padding(.bottom, 20)

                Button {
                    Haptics.light()
                    if page < pages.count - 1 {
                        withAnimation(.snappy) { page += 1 }
                    } else {
                        onDone()
                    }
                } label: {
                    Text(page < pages.count - 1 ? "Continue" : "Get started")
                }
                .buttonStyle(SignalButtonStyle())
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
        }
        .foregroundStyle(Color.rpPaper)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func pageView(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer(minLength: 8)
            Group {
                switch index {
                case 0:
                    ScanTagsArt()
                        .frame(height: 300)
                case 1:
                    ReadyRingArt()
                        .frame(maxWidth: .infinity)
                        .frame(height: 300)
                default:
                    RecordStackArt()
                        .frame(maxWidth: .infinity)
                        .frame(height: 300)
                }
            }
            .id(page == index ? "on-\(index)" : "off-\(index)")
            Spacer(minLength: 8)
            SpecLabel(pages[index].eyebrow, color: Color.rpSignal)
            Text(pages[index].title)
                .font(.system(.largeTitle, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
            Text(pages[index].body)
                .font(.body)
                .foregroundStyle(Color.rpPaper.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
        }
        .padding(.horizontal, 24)
    }
}
