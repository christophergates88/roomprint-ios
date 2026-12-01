import SwiftUI
import UIKit

// MARK: - Blueprint palette
//
// Roomprint's look: deep ink-blue surfaces with a faint drafting grid, warm paper ground,
// one signal red for "record", proof green and caution amber. Everything adapts to dark mode.

extension UIColor {
    convenience init(rgb hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }

    static func rpAdaptive(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light)
        }
    }
}

extension Color {
    /// Blueprint ink: hero surfaces, the logo.
    static let rpInk = Color(uiColor: .rpAdaptive(light: 0x10243F, dark: 0x16294A))
    /// Bottom of the ink gradient.
    static let rpInkDeep = Color(uiColor: .rpAdaptive(light: 0x0A1830, dark: 0x0E1B33))
    /// Warm paper white, used on ink.
    static let rpPaper = Color(red: 244 / 255, green: 239 / 255, blue: 228 / 255)
    /// The red record dot. Use for "record / scan" and for losses.
    static let rpSignal = Color(red: 229 / 255, green: 83 / 255, blue: 61 / 255)
    /// Deeper red for filled buttons with white text (contrast).
    static let rpSignalDeep = Color(red: 204 / 255, green: 66 / 255, blue: 46 / 255)
    /// Proven: serial or receipt on file.
    static let rpProof = Color(uiColor: .rpAdaptive(light: 0x12865F, dark: 0x3DCB94))
    /// Needs attention.
    static let rpCaution = Color(uiColor: .rpAdaptive(light: 0xB86E0B, dark: 0xF2B24A))
    /// Page background: warm paper grey in light, near-black in dark.
    static let rpGround = Color(uiColor: .rpAdaptive(light: 0xF3F1EC, dark: 0x0B0D11))
    /// Cards on the ground.
    static let rpCard = Color(uiColor: .rpAdaptive(light: 0xFFFFFF, dark: 0x171A21))
    /// Raised fill inside a card (chips, wells).
    static let rpWell = Color(uiColor: .rpAdaptive(light: 0xF1EEE7, dark: 0x22262F))
    /// Hairline borders.
    static let rpHairline = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.08) : UIColor(white: 0, alpha: 0.06)
    })

    // Older names, kept so every screen picks up the new palette.
    static let rpNavy = rpInk
    static let rpVellum = rpPaper
    static let rpRecord = rpSignal
    static let rpRecordDeep = rpSignalDeep
}

enum Money {
    static var code: String { Locale.current.currency?.identifier ?? "USD" }

    static func string(_ value: Double) -> String {
        value.formatted(.currency(code: code).precision(.fractionLength(0)))
    }

    /// $38.6K style, for tight spaces.
    static func short(_ value: Double) -> String {
        if abs(value) < 10_000 { return string(value) }
        let symbol = Locale.current.currencySymbol ?? "$"
        let thousands = (value / 1000).formatted(.number.precision(.fractionLength(0...1)))
        return "\(symbol)\(thousands)K"
    }
}

// MARK: - Type

extension Font {
    /// Big rolling numbers.
    static func rpNumber(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Small drafting-style label: "ROOM 02 · KITCHEN".
struct SpecLabel: View {
    let text: String
    var color: Color? = nil

    init(_ text: String, color: Color? = nil) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.semibold).monospaced())
            .tracking(1.1)
            .foregroundStyle(color ?? Color.secondary)
            .lineLimit(1)
    }
}

/// Section heading with an optional trailing label.
struct SectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.weight(.bold))
            Spacer()
            if let trailing {
                SpecLabel(trailing)
            }
        }
        .padding(.top, 6)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Surfaces

/// The drafting grid drawn on ink surfaces.
struct BlueprintGrid: View {
    var spacing: CGFloat = 18
    var color: Color = .white
    var opacity: Double = 0.06

    var body: some View {
        Canvas { context, size in
            var minor = Path()
            var major = Path()
            var index = 0
            var x: CGFloat = 0
            while x <= size.width {
                if index % 4 == 0 {
                    major.move(to: CGPoint(x: x, y: 0)); major.addLine(to: CGPoint(x: x, y: size.height))
                } else {
                    minor.move(to: CGPoint(x: x, y: 0)); minor.addLine(to: CGPoint(x: x, y: size.height))
                }
                x += spacing
                index += 1
            }
            index = 0
            var y: CGFloat = 0
            while y <= size.height {
                if index % 4 == 0 {
                    major.move(to: CGPoint(x: 0, y: y)); major.addLine(to: CGPoint(x: size.width, y: y))
                } else {
                    minor.move(to: CGPoint(x: 0, y: y)); minor.addLine(to: CGPoint(x: size.width, y: y))
                }
                y += spacing
                index += 1
            }
            context.stroke(minor, with: .color(color.opacity(opacity)), lineWidth: 0.5)
            context.stroke(major, with: .color(color.opacity(opacity * 1.9)), lineWidth: 0.8)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Ink gradient + grid + hairline. The hero surface.
struct InkSurface: ViewModifier {
    var radius: CGFloat = 26

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .foregroundStyle(Color.rpPaper)
            .background {
                ZStack {
                    LinearGradient(colors: [.rpInk, .rpInkDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
                    BlueprintGrid()
                    // A soft light in the top corner, like a lamp on a drafting table.
                    RadialGradient(colors: [Color.white.opacity(0.10), .clear],
                                   center: .topTrailing, startRadius: 4, endRadius: 260)
                }
                .clipShape(shape)
            }
            .overlay(shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
            .shadow(color: Color.rpInkDeep.opacity(0.18), radius: 18, x: 0, y: 10)
    }
}

/// White card on the paper ground, with a hairline and a soft lift.
struct CardStyle: ViewModifier {
    var padding: CGFloat = 16
    var radius: CGFloat = 20

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.rpCard, in: shape)
            .overlay(shape.strokeBorder(Color.rpHairline, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.035), radius: 10, x: 0, y: 4)
    }
}

extension View {
    func card(padding: CGFloat = 16, radius: CGFloat = 20) -> some View {
        modifier(CardStyle(padding: padding, radius: radius))
    }

    func inkSurface(radius: CGFloat = 26) -> some View {
        modifier(InkSurface(radius: radius))
    }
}

/// Fades page content out behind a bottom button bar.
struct BottomFade: View {
    var body: some View {
        LinearGradient(stops: [
            .init(color: Color.rpGround.opacity(0), location: 0),
            .init(color: Color.rpGround.opacity(0.92), location: 0.35),
            .init(color: Color.rpGround, location: 1)
        ], startPoint: .top, endPoint: .bottom)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - Buttons

/// The red, filled, full-width action. One per screen.
struct SignalButtonStyle: ButtonStyle {
    var fullWidth = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .padding(.vertical, 16)
            .padding(.horizontal, 22)
            .background(Color.rpSignalDeep.opacity(isEnabled ? 1 : 0.4), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .shadow(color: Color.rpSignalDeep.opacity(isEnabled ? 0.28 : 0), radius: 12, x: 0, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Ink-filled action, used when red would mean "record".
struct InkButtonStyle: ButtonStyle {
    var fullWidth = true
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(scheme == .dark ? Color.rpInkDeep : Color.rpPaper)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .padding(.vertical, 16)
            .padding(.horizontal, 22)
            .background((scheme == .dark ? Color.rpPaper : Color.rpInk).opacity(isEnabled ? 1 : 0.35), in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Soft tinted capsule for secondary actions.
struct SoftButtonStyle: ButtonStyle {
    var tint: Color = .accentColor
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(tint)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .padding(.vertical, 13)
            .padding(.horizontal, 16)
            .background(tint.opacity(configuration.isPressed ? 0.2 : 0.12), in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Cards that press in slightly when tapped.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableStyle {
    static var pressable: PressableStyle { PressableStyle() }
}

/// The red record dot inside a white ring, like a camera's shutter.
struct RecordDot: View {
    var size: CGFloat = 18
    var pulsing = false
    @State private var pulse = false

    var body: some View {
        ZStack {
            if pulsing {
                Circle()
                    .fill(Color.rpSignal.opacity(0.35))
                    .scaleEffect(pulse ? 1.9 : 1)
                    .opacity(pulse ? 0 : 1)
            }
            Circle().strokeBorder(Color.white, lineWidth: size * 0.14)
            Circle().fill(Color.rpSignal).padding(size * 0.24)
        }
        .frame(width: size, height: size)
        .onAppear {
            guard pulsing else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulse = true }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Progress ring

struct ProgressRing: View {
    /// 0...1
    let progress: Double
    var lineWidth: CGFloat = 10
    var tint: Color = .rpProof
    var track: Color = Color.white.opacity(0.14)

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(
                    AngularGradient(colors: [tint.opacity(0.75), tint], center: .center,
                                    startAngle: .degrees(0), endAngle: .degrees(360 * max(0.05, progress))),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .accessibilityHidden(true)
    }
}

/// Colour for a 0–100 readiness score.
func readinessTint(_ score: Int) -> Color {
    switch score {
    case ..<40: return .rpSignal
    case ..<70: return .rpCaution
    default: return .rpProof
    }
}

// MARK: - Chips

struct StatusChip: View {
    enum Kind { case proof, caution, signal, neutral, onInk }

    let text: String
    var symbol: String? = nil
    var kind: Kind = .neutral

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol).font(.caption2.weight(.bold))
            }
            Text(text).font(.caption.weight(.semibold))
        }
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(foreground)
        .background(background, in: Capsule())
    }

    private var foreground: Color {
        switch kind {
        case .proof: return .rpProof
        case .caution: return .rpCaution
        case .signal: return .rpSignalDeep
        case .neutral: return .secondary
        case .onInk: return .rpPaper
        }
    }

    private var background: Color {
        switch kind {
        case .proof: return Color.rpProof.opacity(0.13)
        case .caution: return Color.rpCaution.opacity(0.14)
        case .signal: return Color.rpSignal.opacity(0.13)
        case .neutral: return Color.rpWell
        case .onInk: return Color.white.opacity(0.13)
        }
    }
}

/// Small solid pill, e.g. "PRO".
struct Pill: View {
    let text: String
    var color: Color = .rpRecordDeep

    var body: some View {
        Text(text)
            .font(.caption2.weight(.heavy))
            .tracking(0.6)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(.white)
            .background(color, in: Capsule())
    }
}

// MARK: - Logo

/// The Roomprint mark: house outline, viewfinder corners, red record dot.
struct LogoMark: View {
    var size: CGFloat = 64

    var body: some View {
        Canvas { context, canvasSize in
            let k = canvasSize.width / 64
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * k, y: y * k) }

            let background = Path(roundedRect: CGRect(origin: .zero, size: canvasSize),
                                  cornerRadius: 14 * k, style: .continuous)
            context.fill(background, with: .linearGradient(
                Gradient(colors: [Color(red: 0.09, green: 0.17, blue: 0.30), Color(red: 0.04, green: 0.09, blue: 0.19)]),
                startPoint: .zero, endPoint: CGPoint(x: canvasSize.width, y: canvasSize.height)))

            var house = Path()
            house.move(to: p(12, 29))
            house.addLine(to: p(32, 13))
            house.addLine(to: p(52, 29))
            house.addLine(to: p(52, 51))
            house.addLine(to: p(12, 51))
            house.closeSubpath()
            context.stroke(house, with: .color(.rpPaper),
                           style: StrokeStyle(lineWidth: 4.5 * k, lineJoin: .round))

            let segments: [[(CGFloat, CGFloat)]] = [
                [(21, 34), (21, 31), (24, 31)],
                [(43, 34), (43, 31), (40, 31)],
                [(21, 41), (21, 44), (24, 44)],
                [(43, 41), (43, 44), (40, 44)]
            ]
            var corners = Path()
            for segment in segments {
                guard let first = segment.first else { continue }
                corners.move(to: p(first.0, first.1))
                for point in segment.dropFirst() {
                    corners.addLine(to: p(point.0, point.1))
                }
            }
            context.stroke(corners, with: .color(.rpPaper),
                           style: StrokeStyle(lineWidth: 2.6 * k, lineCap: .round, lineJoin: .round))

            let dot = CGRect(x: (32 - 3.6) * k, y: (37.5 - 3.6) * k, width: 7.2 * k, height: 7.2 * k)
            context.fill(Path(ellipseIn: dot), with: .color(.rpSignal))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Item art

/// An item's photo, or, when there is none, a designed tile: the kind of thing it is, on its own colour.
struct ItemArt: View {
    let data: Data?
    var name: String = ""
    var size: CGFloat = 56
    var radius: CGFloat? = nil

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? size * 0.26, style: .continuous)
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                let kind = ItemKind.guess(name)
                ZStack {
                    LinearGradient(colors: kind.colors(dark: scheme == .dark),
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: kind.symbol)
                        .font(.system(size: size * 0.40, weight: .medium))
                        .foregroundStyle(kind.ink(dark: scheme == .dark))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.rpHairline, lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// The old name for item art, kept for screens that still use it.
struct Thumb: View {
    let data: Data?
    var size: CGFloat = 56
    var symbol: String = "photo"

    var body: some View {
        ItemArt(data: data, name: "", size: size)
    }
}

/// What kind of thing an item is, guessed from its name: a symbol and a colour family.
struct ItemKind {
    let symbol: String
    let hue: Double

    func colors(dark: Bool) -> [Color] {
        dark
            ? [Color(hue: hue, saturation: 0.32, brightness: 0.30), Color(hue: hue, saturation: 0.38, brightness: 0.22)]
            : [Color(hue: hue, saturation: 0.13, brightness: 0.98), Color(hue: hue, saturation: 0.24, brightness: 0.90)]
    }

    func ink(dark: Bool) -> Color {
        dark ? Color(hue: hue, saturation: 0.30, brightness: 0.95) : Color(hue: hue, saturation: 0.55, brightness: 0.42)
    }

    private static let appliance = 0.57, tech = 0.64, furniture = 0.08, kitchen = 0.03, wear = 0.86
    private static let outdoor = 0.37, tools = 0.11, valuables = 0.13, culture = 0.48, other = 0.60

    /// First match wins, so more specific words come first.
    private static let table: [(words: [String], symbol: String, hue: Double)] = [
        (["life jacket", "life vest"], "lifepreserver.fill", outdoor),
        (["pressure washer", "power washer"], "wrench.and.screwdriver.fill", tools),
        (["hair dryer", "styling tools"], "wind", appliance),
        (["refrigerator", "fridge"], "refrigerator.fill", appliance),
        (["freezer"], "snowflake", appliance),
        (["dishwasher"], "dishwasher.fill", appliance),
        (["microwave"], "microwave.fill", appliance),
        (["range", "stove", "oven", "cooktop"], "stove.fill", appliance),
        (["washer", "washing"], "washer.fill", appliance),
        (["dryer"], "dryer.fill", appliance),
        (["vacuum", "roomba"], "fan.fill", appliance),
        (["air conditioner", "heater", "dehumidifier", "fan"], "fan.fill", appliance),
        (["tv", "television"], "tv", tech),
        (["laptop", "macbook", "notebook"], "laptopcomputer", tech),
        (["monitor", "display"], "display", tech),
        (["computer", "imac", "pc"], "desktopcomputer", tech),
        (["printer", "scanner"], "printer.fill", tech),
        (["phone", "iphone"], "iphone", tech),
        (["tablet", "ipad", "kindle"], "ipad", tech),
        (["camera", "lens", "drone"], "camera.fill", tech),
        (["sound bar", "soundbar", "speaker", "sonos", "receiver", "stereo"], "hifispeaker.fill", tech),
        (["headphone", "earbud", "airpods"], "headphones", tech),
        (["console", "playstation", "xbox", "nintendo", "switch", "game"], "gamecontroller.fill", tech),
        (["router", "modem", "network"], "wifi.router.fill", tech),
        (["watch"], "applewatch", valuables),
        (["jewel", "ring", "necklace", "bracelet", "earring", "diamond", "pearl"], "sparkles", valuables),
        (["cash", "coin", "collect"], "banknote.fill", valuables),
        (["art", "painting", "print", "frame", "sculpture"], "photo.artframe", culture),
        (["book"], "books.vertical.fill", culture),
        (["guitar"], "guitars.fill", culture),
        (["piano", "keyboard"], "pianokeys", culture),
        (["sofa", "couch", "sectional", "loveseat"], "sofa.fill", furniture),
        (["recliner", "armchair", "lounge"], "chair.lounge.fill", furniture),
        (["chair", "stool", "bench"], "chair.fill", furniture),
        (["bed", "mattress", "crib"], "bed.double.fill", furniture),
        (["dresser", "cabinet", "nightstand", "bookcase", "shelf", "shelving", "wardrobe"], "cabinet.fill", furniture),
        (["table", "desk"], "table.furniture.fill", furniture),
        (["lamp", "light", "chandelier"], "lamp.floor.fill", furniture),
        (["rug", "carpet"], "square.grid.3x3.fill", furniture),
        (["curtain", "blind", "drape"], "blinds.horizontal.closed", furniture),
        (["mirror"], "oval.portrait.fill", furniture),
        (["cookware", "pan", "pot", "skillet"], "frying.pan.fill", kitchen),
        (["espresso", "coffee", "kettle"], "cup.and.saucer.fill", kitchen),
        (["glass", "wine", "barware"], "wineglass.fill", kitchen),
        (["dish", "plate", "china", "silverware", "flatware", "utensil", "knife", "knives", "mixer", "blender",
          "toaster", "appliances", "pantry", "food"], "fork.knife", kitchen),
        (["clothing", "clothes", "shirt", "jacket", "coat", "dress", "suit", "handbag", "purse", "bag"], "tshirt.fill", wear),
        (["shoe", "boot", "sneaker"], "shoeprints.fill", wear),
        (["towel", "linen", "bedding", "pillow", "blanket", "sheets"], "square.stack.fill", wear),
        (["toiletr", "cosmetic", "makeup", "perfume"], "drop.fill", wear),
        (["luggage", "suitcase"], "suitcase.fill", wear),
        (["toy", "stroller", "car seat", "children"], "teddybear.fill", wear),
        (["mower", "lawn", "garden", "plant", "planter", "hose"], "leaf.fill", outdoor),
        (["grill", "smoker", "fire pit"], "flame.fill", outdoor),
        (["patio", "outdoor"], "sun.max.fill", outdoor),
        (["bike", "bicycle"], "bicycle", outdoor),
        (["kayak", "canoe", "paddle", "boat", "jet ski", "life jacket", "water"], "sailboat.fill", outdoor),
        (["fishing", "fish"], "fish.fill", outdoor),
        (["camping", "tent", "cooler"], "tent.fill", outdoor),
        (["golf", "ball", "sports", "dumbbell", "treadmill", "weights", "fitness", "peloton"], "figure.run", outdoor),
        (["tool", "drill", "saw", "wrench", "ladder", "pressure washer", "generator", "compressor"],
         "wrench.and.screwdriver.fill", tools),
        (["holiday", "decoration", "decor"], "gift.fill", tools),
        (["medicine", "first aid"], "cross.case.fill", other),
        (["car", "truck", "tire"], "car.fill", tools)
    ]

    static func guess(_ name: String) -> ItemKind {
        let lower = " " + name.lowercased() + " "
        let words = Set(name.lowercased().split { !$0.isLetter }.map(String.init))
        for entry in table {
            for word in entry.words {
                let hit = word.contains(" ")
                    ? lower.contains(word)
                    : words.contains(word) || words.contains(word + "s") || words.contains(word + "es")
                        || (word.count >= 5 && words.contains { $0.hasPrefix(word) })
                if hit { return ItemKind(symbol: entry.symbol, hue: entry.hue) }
            }
        }
        return ItemKind(symbol: "shippingbox.fill", hue: other)
    }
}

// MARK: - Haptics

@MainActor
enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
