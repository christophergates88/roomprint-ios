import SwiftUI

/// Viewfinder corners on a drafting grid, with a red scan line sweeping over the subject.
/// Used wherever the app invites someone to film a room.
struct ViewfinderArt: View {
    var symbol: String = "sofa.fill"
    var animate = true
    @State private var sweep = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let inset: CGFloat = 18
            ZStack {
                BlueprintGrid(spacing: 16, opacity: 0.07)
                ViewfinderCorners(length: min(size.width, size.height) * 0.14)
                    .stroke(Color.rpPaper.opacity(0.9), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .padding(inset)
                if !symbol.isEmpty {
                    Image(systemName: symbol)
                        .font(.system(size: min(size.width, size.height) * 0.30, weight: .light))
                        .foregroundStyle(Color.rpPaper.opacity(0.88))
                }
                // The scan line.
                LinearGradient(colors: [Color.rpSignal.opacity(0), Color.rpSignal.opacity(0.35), Color.rpSignal.opacity(0)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 46)
                    .overlay(Rectangle().fill(Color.rpSignal).frame(height: 2))
                    .padding(.horizontal, inset + 6)
                    .offset(y: sweep ? size.height / 2 - inset - 14 : -size.height / 2 + inset + 14)
                    .blendMode(.screen)
            }
            .frame(width: size.width, height: size.height)
        }
        .clipped()
        .onAppear {
            guard animate else { return }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { sweep = true }
        }
        .accessibilityHidden(true)
    }
}

/// The four L-shaped corners of a camera viewfinder.
struct ViewfinderCorners: Shape {
    var length: CGFloat = 28

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let l = min(length, rect.width / 3, rect.height / 3)
        // top left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + l))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + l, y: rect.minY))
        // top right
        path.move(to: CGPoint(x: rect.maxX - l, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + l))
        // bottom right
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - l))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - l, y: rect.maxY))
        // bottom left
        path.move(to: CGPoint(x: rect.minX + l, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - l))
        return path
    }
}

/// A found-item tag, the way the scan labels things: symbol, name, value.
struct FoundTag: View {
    let symbol: String
    let name: String
    let value: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .frame(width: 22, height: 22)
                .background(Color.rpInk.opacity(0.08), in: Circle())
            Text(name)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Text(value)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(Color.rpProof)
        }
        .foregroundStyle(Color(red: 0.09, green: 0.13, blue: 0.2))
        .padding(.leading, 5)
        .padding(.trailing, 10)
        .padding(.vertical, 5)
        .background(Color.rpPaper, in: Capsule())
        .shadow(color: .black.opacity(0.25), radius: 8, x: 0, y: 4)
    }
}

/// Onboarding art: a room in the viewfinder, with tags popping onto what the scan finds.
struct ScanTagsArt: View {
    @State private var shown = 0
    private let tags: [(String, String, String, CGPoint)] = [
        ("sofa.fill", "Sectional sofa", "$2,400", CGPoint(x: -0.16, y: -0.30)),
        ("tv", "65-inch 4K TV", "$1,300", CGPoint(x: 0.14, y: 0.02)),
        ("lamp.floor.fill", "Floor lamp × 2", "$360", CGPoint(x: -0.10, y: 0.31))
    ]

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                ViewfinderArt(symbol: "sofa.fill")
                    .background(LinearGradient(colors: [.rpInk, .rpInkDeep], startPoint: .top, endPoint: .bottom))
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                ForEach(tags.indices, id: \.self) { index in
                    let tag = tags[index]
                    FoundTag(symbol: tag.0, name: tag.1, value: tag.2)
                        .offset(x: tag.3.x * proxy.size.width, y: tag.3.y * proxy.size.height)
                        .scaleEffect(shown > index ? 1 : 0.6)
                        .opacity(shown > index ? 1 : 0)
                }
            }
        }
        .onAppear {
            shown = 0
            for index in tags.indices {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + Double(index) * 0.55) {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { shown = index + 1 }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Onboarding art: the readiness ring filling, with the checks that feed it.
struct ReadyRingArt: View {
    @State private var progress: Double = 0
    @State private var checks = 0
    private let lines = ["Every room filmed", "Serials and receipts", "Copy saved off the phone"]

    var body: some View {
        VStack(spacing: 22) {
            ZStack {
                ProgressRing(progress: progress, lineWidth: 16, tint: .rpProof, track: Color.white.opacity(0.12))
                VStack(spacing: 2) {
                    Text("\(Int(progress * 100))")
                        .font(.rpNumber(54))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: progress))
                    SpecLabel("Claim-ready", color: Color.rpPaper.opacity(0.65))
                }
                .foregroundStyle(Color.rpPaper)
            }
            .frame(width: 190, height: 190)

            VStack(alignment: .leading, spacing: 10) {
                ForEach(lines.indices, id: \.self) { index in
                    HStack(spacing: 10) {
                        Image(systemName: checks > index ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(checks > index ? Color.rpProof : Color.rpPaper.opacity(0.35))
                        Text(lines[index])
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.rpPaper.opacity(checks > index ? 0.95 : 0.5))
                    }
                }
            }
        }
        .onAppear {
            progress = 0
            checks = 0
            withAnimation(.easeOut(duration: 1.6).delay(0.3)) { progress = 0.94 }
            for index in lines.indices {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + Double(index) * 0.45) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { checks = index + 1 }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Onboarding art: the finished record as a stack of pages.
struct RecordStackArt: View {
    @State private var spread = false
    private let widths: [CGFloat] = [70, 52, 84, 60, 74]

    var body: some View {
        ZStack {
            page(rotation: -9, offset: CGSize(width: -26, height: 14), opacity: 0.55)
            page(rotation: 6, offset: CGSize(width: 24, height: 8), opacity: 0.75)
            frontPage
        }
        .frame(width: 210, height: 270)
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.75).delay(0.2)) { spread = true }
        }
        .accessibilityHidden(true)
    }

    private func page(rotation: Double, offset: CGSize, opacity: Double) -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.rpPaper.opacity(opacity))
            .frame(width: 190, height: 250)
            .rotationEffect(.degrees(spread ? rotation : 0))
            .offset(spread ? offset : .zero)
    }

    private var frontPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                LogoMark(size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text("HOME RECORD").font(.system(size: 7, weight: .bold, design: .monospaced)).tracking(1)
                    Text("Our House").font(.system(size: 12, weight: .bold))
                }
            }
            Text("$38,570")
                .font(.rpNumber(24))
            ForEach(0..<5, id: \.self) { row in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3).fill(Color.rpInk.opacity(0.12)).frame(width: 18, height: 18)
                    RoundedRectangle(cornerRadius: 2).fill(Color.rpInk.opacity(0.22)).frame(width: widths[row], height: 5)
                    Spacer()
                    RoundedRectangle(cornerRadius: 2).fill(Color.rpInk.opacity(0.3)).frame(width: 26, height: 5)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.rpProof)
                Text("Claim-ready").font(.system(size: 10, weight: .semibold))
            }
        }
        .foregroundStyle(Color(red: 0.09, green: 0.13, blue: 0.2))
        .padding(16)
        .frame(width: 190, height: 250, alignment: .topLeading)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.3), radius: 18, x: 0, y: 12)
    }
}
