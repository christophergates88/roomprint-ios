import SwiftUI
import SwiftData
import StoreKit

/// One home: the value and its Claim Readiness, the next best step, rooms, where the value is, and tools.
/// A floating Scan button is always in reach.
struct HomeDetailView: View {
    @Bindable var home: Home
    var homes: [Home] = []
    var onSwitch: (Home) -> Void = { _ in }
    var onAddHome: () -> Void = {}
    var onDelete: (Home) -> Void = { _ in }

    @Environment(\.modelContext) private var context
    @Environment(ScanStore.self) private var scans
    @Environment(\.requestReview) private var requestReview
    @AppStorage("rp.askedForReview") private var askedForReview = false
    @AppStorage("rp.exportedOnce") private var exportedOnce = false

    @State private var showAddRoom = false
    @State private var showExport = false
    @State private var showEdit = false
    @State private var showReview = false
    @State private var showCoverage = false
    @State private var showClaim = false
    @State private var showReadiness = false
    @State private var showScanPicker = false
    @State private var showSearch = false
    @State private var showSettings = false
    @State private var showScanCredits = false
    @State private var showPaywall = false
    @State private var confirmDelete = false
    @State private var editingItem: Item?
    @State private var scanRoom: Room?
    /// Something chosen inside a sheet, run once that sheet has closed.
    @State private var queued: Readiness.Action?
    @State private var demoPDF: IdentifiedURL?
    @State private var demoShown = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        let readiness = Readiness(home: home)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header

                Button { showReadiness = true } label: {
                    HomeHero(home: home, readiness: readiness)
                }
                .buttonStyle(.pressable)
                .accessibilityHint("Shows what makes up your Claim Readiness")

                if let step = readiness.next {
                    NextStepCard(step: step) { perform(step.action) }
                } else if home.itemCount > 0 {
                    ClaimReadyCard()
                }

                roomsSection

                if home.totalValue > 0 {
                    ValueSplit(home: home)
                }

                toolsSection

                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                    Text("Private. Saved only on this iPhone, as you go.")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Color.rpGround.ignoresSafeArea())
        .navigationTitle(home.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Color.clear.frame(width: 1, height: 1)
            }
            ToolbarItem(placement: .topBarLeading) {
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Settings")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { showSearch = true } label: { Image(systemName: "magnifyingglass") }
                    .accessibilityLabel("Search items")
                Menu {
                    Button("Save or share the record", systemImage: "square.and.arrow.up") { showExport = true }
                    Button("Coverage check", systemImage: "checkmark.shield") { showCoverage = true }
                    Button("Claim mode", systemImage: "flame") { showClaim = true }
                    Divider()
                    Button("Add a room", systemImage: "plus.square") { showAddRoom = true }
                    Button("Edit home", systemImage: "pencil") { showEdit = true }
                    Button("Delete home", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("More")
            }
        }
        .safeAreaInset(edge: .bottom) { scanButton }
        .navigationDestination(isPresented: $showReview) { ReviewView(home: home) }
        .sheet(isPresented: $showAddRoom, onDismiss: runQueued) { AddRoomSheet(home: home) }
        .sheet(isPresented: $showCoverage) { CoverageView(home: home) }
        .sheet(isPresented: $showClaim) { ClaimView(home: home) }
        .sheet(isPresented: $showEdit) { EditHomeSheet(home: home) }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showScanCredits) { ScanCreditsView() }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(isPresented: $showExport, onDismiss: askForReviewOnce) { ExportView(home: home) }
        .sheet(isPresented: $showReadiness, onDismiss: runQueued) {
            ReadinessView(home: home) { action in queued = action }
        }
        .sheet(isPresented: $showScanPicker, onDismiss: runQueued) {
            ScanRoomPicker(home: home) { room in queued = .scan(room) }
        }
        .sheet(isPresented: $showSearch, onDismiss: runQueued) {
            SearchView(home: home) { item in queued = .item(item) }
        }
        .sheet(item: $editingItem) { item in
            if let room = item.room {
                ItemEditorView(room: room, item: item)
            }
        }
        .sheet(item: $demoPDF) { file in
            PDFPreviewView(url: file.url, title: "\(home.name) record")
        }
        .fullScreenCover(item: $scanRoom) { room in
            ScanView(room: room)
        }
        .confirmationDialog("Delete \(home.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete home and everything in it", role: .destructive) { onDelete(home) }
        } message: {
            Text("This removes every room, item and photo for this home. It can't be undone.")
        }
        .onAppear(perform: showDemoScreen)
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            SpecLabel(homes.count > 1 ? "Home record · \(homes.count) homes" : "Home record")
            Menu {
                ForEach(homes) { other in
                    Button {
                        if other.key != home.key { onSwitch(other) }
                    } label: {
                        if other.key == home.key {
                            Label(other.name, systemImage: "checkmark")
                        } else {
                            Text(other.name)
                        }
                    }
                }
                Divider()
                Button("Add a home", systemImage: "plus", action: onAddHome)
                Button("Edit this home", systemImage: "pencil") { showEdit = true }
            } label: {
                HStack(spacing: 8) {
                    Text(home.name)
                        .font(.largeTitle.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Image(systemName: "chevron.down")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(Color.primary)
                .contentShape(Rectangle())
            }
            .accessibilityHint("Switch homes")
            if !home.address.trimmed.isEmpty {
                Text(home.address)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    // MARK: Rooms

    private var roomsSection: some View {
        let rooms = home.sortedRooms
        let recorded = rooms.filter { !$0.items.isEmpty }.count
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Rooms", trailing: rooms.isEmpty ? nil : "\(recorded) of \(rooms.count) recorded")
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(rooms.indices, id: \.self) { index in
                    let room = rooms[index]
                    NavigationLink(value: room) {
                        RoomTile(room: room, number: index + 1)
                    }
                    .buttonStyle(.pressable)
                    .contextMenu {
                        Button("Scan this room", systemImage: "video.fill") { beginScan(room) }
                    }
                }
                Button { showAddRoom = true } label: { AddRoomTile() }
                    .buttonStyle(.pressable)
            }
        }
    }

    // MARK: Tools

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Protect")
            LazyVGrid(columns: columns, spacing: 12) {
                Button { showCoverage = true } label: {
                    ToolTile(symbol: coverageSymbol, title: "Coverage check", status: coverageStatus, tint: coverageTint)
                }
                .buttonStyle(.pressable)
                Button { showExport = true } label: {
                    ToolTile(symbol: "square.and.arrow.up", title: "Save a copy", status: exportStatus,
                             tint: home.lastExportedAt == nil ? .rpCaution : .accentColor)
                }
                .buttonStyle(.pressable)
                .disabled(home.itemCount == 0)
                Button { showReview = true } label: {
                    ToolTile(symbol: "checklist", title: "Fix list",
                             status: home.needsReviewCount == 0 ? "All set" : "\(home.needsReviewCount) to fix",
                             tint: home.needsReviewCount == 0 ? .rpProof : .rpCaution)
                }
                .buttonStyle(.pressable)
                Button { showClaim = true } label: {
                    ToolTile(symbol: "flame.fill", title: "Claim mode",
                             status: home.claimedItems.isEmpty ? "Had a loss?" : "\(Money.short(home.claimedValue)) marked",
                             tint: .rpSignal)
                }
                .buttonStyle(.pressable)
            }
        }
    }

    private var coverageSymbol: String {
        home.coverageGap > 0 ? "exclamationmark.shield.fill" : "checkmark.shield.fill"
    }

    private var coverageStatus: String {
        if home.coverageLimit <= 0 { return "Not checked yet" }
        if home.coverageGap > 0 { return "\(Money.short(home.coverageGap)) over limit" }
        return "Within your limit"
    }

    private var coverageTint: Color {
        if home.coverageLimit <= 0 { return .accentColor }
        return home.coverageGap > 0 ? .rpSignal : .rpProof
    }

    private var exportStatus: String {
        if let last = home.lastExportedAt { return "Saved \(last.formatted(.dateTime.month(.abbreviated).day()))" }
        return home.itemCount == 0 ? "Nothing to save yet" : "Not saved yet"
    }

    // MARK: Scan button

    private var scanButton: some View {
        Button {
            if home.rooms.isEmpty { showAddRoom = true } else { showScanPicker = true }
        } label: {
            HStack(spacing: 10) {
                RecordDot(size: 20)
                Text("Scan a room")
            }
        }
        .buttonStyle(SignalButtonStyle(fullWidth: false))
        .frame(maxWidth: .infinity)
        .padding(.top, 20)
        .padding(.bottom, 6)
        .background(BottomFade())
    }

    // MARK: Actions

    private func runQueued() {
        guard let action = queued else { return }
        queued = nil
        perform(action)
    }

    private func perform(_ action: Readiness.Action) {
        switch action {
        case .scan(let room): beginScan(room)
        case .item(let item): editingItem = item
        case .review: showReview = true
        case .export: showExport = true
        case .pickRoomToScan: showScanPicker = true
        case .addRoom: showAddRoom = true
        }
    }

    private func beginScan(_ room: Room) {
        if scans.canScan { scanRoom = room } else { showScanCredits = true }
    }

    /// After the first record has been exported (the moment the app has proved itself), ask once for an
    /// App Store rating. iOS decides whether the prompt actually shows and limits how often.
    private func askForReviewOnce() {
        guard exportedOnce, !askedForReview, !Demo.isOn, home.itemCount >= 10 else { return }
        askedForReview = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { requestReview() }
    }

    /// Screenshot/demo mode: open a screen on its own.
    private func showDemoScreen() {
        guard Demo.isOn, !demoShown else { return }
        demoShown = true
        let later: (@escaping () -> Void) -> Void = { show in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: show)
        }
        switch Demo.screen {
        case "export": later { showExport = true }
        case "coverage": later { showCoverage = true }
        case "readiness": later { showReadiness = true }
        case "picker", "homes": later { showScanPicker = true }
        case "search": later { showSearch = true }
        case "settings": later { showSettings = true }
        case "paywall": later { showPaywall = true }
        case "claim":
            for room in home.rooms where room.name == "Kitchen" || room.name == "Living room" {
                for item in room.items { item.lossStatus = "lost" }
            }
            home.lossCause = "Fire"
            later { showClaim = true }
        case "pdf":
            later {
                let report = ReportData(home: home, includePhotos: true)
                if let url = try? PDFExporter.writePDF(report, password: nil) {
                    demoPDF = IdentifiedURL(url: url)
                }
            }
        default:
            break
        }
    }
}

// MARK: - Hero

struct HomeHero: View {
    let home: Home
    let readiness: Readiness
    @State private var shownValue: Double = 0
    @State private var shownScore: Double = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    SpecLabel("Replacement value", color: Color.rpPaper.opacity(0.62))
                    Text(Money.string(shownValue))
                        .font(.rpNumber(38))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: shownValue))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text("\(home.itemCount) items · \(home.rooms.count) rooms")
                        .font(.subheadline)
                        .foregroundStyle(Color.rpPaper.opacity(0.72))
                }
                Spacer(minLength: 6)
                ZStack {
                    ProgressRing(progress: shownScore / 100, lineWidth: 8, tint: readinessTint(readiness.score))
                    VStack(spacing: 1) {
                        Text("\(Int(shownScore))")
                            .font(.rpNumber(26))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: shownScore))
                        Text("READY")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .tracking(1)
                            .opacity(0.65)
                    }
                }
                .frame(width: 86, height: 86)
            }

            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(height: 1)

            HStack(spacing: 8) {
                Circle()
                    .fill(readinessTint(readiness.score))
                    .frame(width: 8, height: 8)
                Text(readiness.headline)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if home.needsReviewCount > 0 {
                    StatusChip(text: "\(home.needsReviewCount) to fix", kind: .onInk)
                }
                Text("Details")
                    .font(.caption.weight(.semibold))
                    .opacity(0.7)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .opacity(0.55)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .inkSurface()
        .accessibilityElement(children: .combine)
        .onAppear(perform: animate)
        .onChange(of: home.totalValue) { animate() }
        .onChange(of: readiness.score) { animate() }
    }

    private func animate() {
        withAnimation(.spring(duration: 1.1, bounce: 0.15)) {
            shownValue = home.totalValue
            shownScore = Double(readiness.score)
        }
    }
}

// MARK: - Next step

struct NextStepCard: View {
    let step: Readiness.Step
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: step.symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 48, height: 48)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        SpecLabel("Next step")
                        Text("+\(step.gain) pts")
                            .font(.caption2.weight(.bold).monospaced())
                            .foregroundStyle(Color.rpProof)
                    }
                    Text(step.title)
                        .font(.headline)
                        .foregroundStyle(Color.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(step.detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 4)
                Image(systemName: "arrow.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
            }
            .card()
        }
        .buttonStyle(.pressable)
    }
}

struct ClaimReadyCard: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.title2)
                .foregroundStyle(Color.rpProof)
                .frame(width: 48, height: 48)
                .background(Color.rpProof.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text("Claim-ready")
                    .font(.headline)
                Text("Every room recorded and proven. Add new things as you buy them.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

// MARK: - Rooms

struct RoomTile: View {
    let room: Room
    var number: Int = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Image(systemName: room.symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(room.items.isEmpty ? Color.secondary : Color.accentColor)
                    .frame(width: 42, height: 42)
                    .background((room.items.isEmpty ? Color.rpWell : Color.accentColor.opacity(0.12)),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Spacer()
                SpecLabel(String(format: "%02d", number))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(room.name)
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if room.items.isEmpty {
                    Text("Not filmed yet")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.rpCaution)
                } else {
                    Text(Money.string(room.totalValue))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.primary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                MeterBar(value: room.completeness, tint: room.items.isEmpty ? .rpWell : readinessTint(Int(room.completeness * 100)))
                Text(room.items.isEmpty ? "Ready to scan" : "\(room.itemCount) items · \(room.provenCount) proven")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .card(padding: 14)
        .accessibilityElement(children: .combine)
    }
}

/// Thin progress capsule.
struct MeterBar: View {
    let value: Double
    var tint: Color = .rpProof
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.rpWell)
                Capsule()
                    .fill(tint)
                    .frame(width: value > 0 ? max(height, proxy.size.width * min(1, value)) : 0)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct AddRoomTile: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
            Text("Add room")
                .font(.headline)
        }
        .foregroundStyle(Color.accentColor)
        .frame(maxWidth: .infinity, minHeight: 156)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
        )
        .contentShape(Rectangle())
    }
}

// MARK: - Where the value is

struct ValueSplit: View {
    let home: Home

    static let palette: [Color] = [
        Color(uiColor: .rpAdaptive(light: 0x2552C9, dark: 0x7FA2FF)),
        .rpSignal,
        .rpProof,
        .rpCaution,
        Color(uiColor: .rpAdaptive(light: 0x7A4FC9, dark: 0xB396FF)),
        Color(uiColor: .rpAdaptive(light: 0x1C8C9C, dark: 0x5CCFDD)),
        Color(uiColor: .rpAdaptive(light: 0x8A8F99, dark: 0x9CA1AB))
    ]

    var body: some View {
        let rooms = home.sortedRooms.filter { $0.totalValue > 0 }.sorted { $0.totalValue > $1.totalValue }
        let total = max(1, home.totalValue)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SpecLabel("Where the value is")
                Spacer()
                SpecLabel(Money.short(home.totalValue))
            }
            GeometryReader { proxy in
                let gaps = CGFloat(max(0, rooms.count - 1)) * 3
                HStack(spacing: 3) {
                    ForEach(rooms.indices, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(color(index))
                            .frame(width: max(3, (proxy.size.width - gaps) * rooms[index].totalValue / total))
                    }
                }
            }
            .frame(height: 14)
            .clipShape(Capsule())

            VStack(spacing: 9) {
                ForEach(Array(rooms.prefix(5).indices), id: \.self) { index in
                    let room = rooms[index]
                    HStack(spacing: 10) {
                        Circle().fill(color(index)).frame(width: 8, height: 8)
                        Text(room.name)
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer()
                        Text(Money.string(room.totalValue))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                        Text("\(Int((room.totalValue / total * 100).rounded()))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 38, alignment: .trailing)
                    }
                }
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func color(_ index: Int) -> Color {
        Self.palette[min(index, Self.palette.count - 1)]
    }
}

// MARK: - Tools

struct ToolTile: View {
    let symbol: String
    let title: String
    let status: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .card(padding: 14, radius: 18)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Add a room

struct AddRoomSheet: View {
    let home: Home
    var onAdded: (Room) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var customName = ""

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 10)]

    private var available: [RoomPreset] {
        let used = Set(home.rooms.map { $0.name })
        return RoomPreset.all.filter { !used.contains($0.name) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        SpecLabel("Name your own")
                        HStack(spacing: 10) {
                            TextField("e.g. Guest room", text: $customName)
                                .submitLabel(.done)
                                .onSubmit(addCustom)
                                .padding(14)
                                .background(Color.rpCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            Button("Add", action: addCustom)
                                .buttonStyle(SoftButtonStyle(fullWidth: false))
                                .disabled(customName.trimmed.isEmpty)
                        }
                    }
                    if !available.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SpecLabel("Common rooms")
                            LazyVGrid(columns: columns, spacing: 10) {
                                ForEach(available) { preset in
                                    RoomChip(preset: preset, isOn: false) {
                                        add(name: preset.name, symbol: preset.symbol)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(18)
            }
            .background(Color.rpGround.ignoresSafeArea())
            .navigationTitle("Add a room")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func addCustom() {
        guard !customName.trimmed.isEmpty else { return }
        add(name: customName.trimmed, symbol: RoomPreset.customSymbol)
    }

    private func add(name: String, symbol: String) {
        let nextOrder = (home.rooms.map { $0.order }.max() ?? -1) + 1
        let room = Room(name: name, symbol: symbol, order: nextOrder)
        context.insert(room)
        room.home = home
        Haptics.tap()
        onAdded(room)
        dismiss()
    }
}

// MARK: - Fix list

/// Every item across the home that still needs a value or proof. Tap one, fix it, it drops off.
struct ReviewView: View {
    @Bindable var home: Home
    @State private var editing: Item?

    /// No name or no value: these count for $0 on a claim.
    private var needDetails: [Item] {
        home.allItems.filter { $0.needsDetails }.sorted { $0.createdAt > $1.createdAt }
    }
    /// Named and valued, but no serial number or receipt. Most valuable first.
    private var needProof: [Item] {
        home.allItems.filter { !$0.hasProof && !$0.needsDetails }.sorted { $0.totalValue > $1.totalValue }
    }

    var body: some View {
        List {
            if needDetails.isEmpty && needProof.isEmpty {
                ContentUnavailableView {
                    Label("All set", systemImage: "checkmark.seal.fill")
                } description: {
                    Text("Every item has a name, a value, and proof.")
                }
                .listRowBackground(Color.clear)
            }
            if !needDetails.isEmpty {
                Section {
                    ForEach(needDetails) { item in reviewRow(item) }
                } header: {
                    Text("Missing a name or value")
                        .textCase(nil)
                } footer: {
                    Text("A claim pays on the value, so these count for $0 until they're filled in.")
                }
            }
            if !needProof.isEmpty {
                Section {
                    ForEach(needProof) { item in reviewRow(item) }
                } header: {
                    Text("Missing proof · \(Money.string(needProof.reduce(0) { $0 + $1.totalValue }))")
                        .textCase(nil)
                } footer: {
                    Text("Proof is a serial number or a receipt photo — either one. The most expensive things are first.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.rpGround)
        .navigationTitle("Fix list")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { item in
            if let room = item.room {
                ItemEditorView(room: room, item: item)
            }
        }
    }

    private func reviewRow(_ item: Item) -> some View {
        Button {
            editing = item
        } label: {
            ItemRow(item: item, showRoom: true)
        }
        .buttonStyle(.plain)
    }
}
