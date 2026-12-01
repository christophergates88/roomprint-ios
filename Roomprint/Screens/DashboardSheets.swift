import SwiftUI
import SwiftData

// MARK: - Claim Readiness

/// What makes up the score, and every step that would raise it.
struct ReadinessView: View {
    let home: Home
    /// Chosen step; the dashboard runs it once this sheet has closed.
    let onAction: (Readiness.Action) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var shown: Double = 0

    var body: some View {
        let readiness = Readiness(home: home)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(spacing: 16) {
                        ZStack {
                            ProgressRing(progress: shown / 100, lineWidth: 14, tint: readinessTint(readiness.score))
                            VStack(spacing: 2) {
                                Text("\(Int(shown))")
                                    .font(.rpNumber(56))
                                    .monospacedDigit()
                                    .contentTransition(.numericText(value: shown))
                                SpecLabel("of 100", color: Color.rpPaper.opacity(0.6))
                            }
                        }
                        .frame(width: 176, height: 176)
                        .padding(.top, 6)
                        Text(readiness.headline)
                            .font(.title2.weight(.bold))
                        Text("How well this record would hold up in a claim: every room filmed, proof behind the value, photos, and a current copy kept somewhere other than this phone.")
                            .font(.subheadline)
                            .foregroundStyle(Color.rpPaper.opacity(0.78))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .inkSurface()

                    if !readiness.steps.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: "Raise your score")
                            ForEach(readiness.steps) { step in
                                Button {
                                    onAction(step.action)
                                    dismiss()
                                } label: {
                                    StepRow(step: step)
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "What counts")
                        VStack(spacing: 16) {
                            ForEach(readiness.parts) { part in
                                PartRow(part: part)
                            }
                        }
                        .card()
                    }

                    Text("Roomprint scores your record, not your policy. Your insurer decides what a claim pays.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(18)
            }
            .background(Color.rpGround.ignoresSafeArea())
            .navigationTitle("Claim Readiness")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                withAnimation(.spring(duration: 1.1, bounce: 0.15)) { shown = Double(readiness.score) }
            }
        }
    }
}

private struct StepRow: View {
    let step: Readiness.Step

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: step.symbol)
                .font(.headline)
                .foregroundStyle(Color.accentColor)
                .frame(width: 40, height: 40)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(step.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.leading)
                Text(step.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            Text("+\(step.gain)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Color.rpProof)
        }
        .card(padding: 14, radius: 18)
    }
}

private struct PartRow: View {
    let part: Readiness.Part

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: part.symbol)
                .font(.subheadline)
                .foregroundStyle(readinessTint(Int(part.fraction * 100)))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(part.title).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(Int(part.earned.rounded())) / \(Int(part.possible))")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                MeterBar(value: part.fraction, tint: readinessTint(Int(part.fraction * 100)))
                Text(part.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Which room to scan

struct ScanRoomPicker: View {
    let home: Home
    let onPick: (Room) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 10)]

    private var unusedPresets: [RoomPreset] {
        let used = Set(home.rooms.map { $0.name })
        return RoomPreset.all.filter { !used.contains($0.name) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Which room are you in?")
                            .font(.title2.weight(.bold))
                        Text("Film one room at a time, slowly. You approve every item before it's saved.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 10) {
                        ForEach(home.sortedRooms) { room in
                            Button { pick(room) } label: { row(room) }
                                .buttonStyle(.pressable)
                        }
                    }

                    if !unusedPresets.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SpecLabel("Somewhere else")
                            LazyVGrid(columns: columns, spacing: 10) {
                                ForEach(unusedPresets) { preset in
                                    RoomChip(preset: preset, isOn: false) { addAndPick(preset) }
                                }
                            }
                        }
                    }
                }
                .padding(18)
            }
            .background(Color.rpGround.ignoresSafeArea())
            .navigationTitle("Scan a room")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ room: Room) -> some View {
        HStack(spacing: 14) {
            Image(systemName: room.symbol)
                .font(.headline)
                .foregroundStyle(room.items.isEmpty ? Color.rpSignalDeep : Color.accentColor)
                .frame(width: 42, height: 42)
                .background((room.items.isEmpty ? Color.rpSignal : Color.accentColor).opacity(0.12),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(room.name)
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                Text(room.items.isEmpty
                     ? "Not filmed yet"
                     : "\(room.itemCount) items · \(Money.string(room.totalValue)) · scan again to add more")
                    .font(.caption)
                    .foregroundStyle(room.items.isEmpty ? Color.rpCaution : Color.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Image(systemName: "record.circle")
                .font(.title2)
                .foregroundStyle(Color.rpSignal)
        }
        .card(padding: 14, radius: 18)
    }

    private func pick(_ room: Room) {
        Haptics.light()
        onPick(room)
        dismiss()
    }

    private func addAndPick(_ preset: RoomPreset) {
        let nextOrder = (home.rooms.map { $0.order }.max() ?? -1) + 1
        let room = Room(name: preset.name, symbol: preset.symbol, order: nextOrder)
        context.insert(room)
        room.home = home
        pick(room)
    }
}

// MARK: - Search

/// Finds any item in the home by name, brand, model, serial number or note.
struct SearchView: View {
    let home: Home
    let onOpen: (Item) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var focused: Bool

    private var results: [Item] {
        let words = query.trimmed.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return home.allItems
            .filter { item in
                let haystack = [item.name, item.brand, item.modelNumber, item.serial, item.notes, item.room?.name ?? ""]
                    .joined(separator: " ")
                return words.allSatisfy { haystack.localizedStandardContains($0) }
            }
            .sorted { $0.totalValue > $1.totalValue }
    }

    private var mostValuable: [Item] {
        Array(home.allItems.sorted { $0.totalValue > $1.totalValue }.prefix(6))
    }

    var body: some View {
        NavigationStack {
            List {
                if query.trimmed.isEmpty {
                    if !mostValuable.isEmpty {
                        Section {
                            ForEach(mostValuable) { item in resultRow(item) }
                        } header: {
                            Text("Most valuable").textCase(nil)
                        }
                    }
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(results) { item in resultRow(item) }
                    } header: {
                        Text(results.count == 1 ? "1 item" : "\(results.count) items").textCase(nil)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.rpGround)
            .safeAreaInset(edge: .top) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Items, brands, serial numbers", text: $query)
                        .focused($focused)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                        }
                        .accessibilityLabel("Clear")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color.rpCard, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.rpHairline, lineWidth: 1))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.rpGround)
            }
            .navigationTitle("Search \(home.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                if Demo.isOn {
                    query = "dell"
                } else {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true }
                }
            }
        }
    }

    private func resultRow(_ item: Item) -> some View {
        Button {
            onOpen(item)
            dismiss()
        } label: {
            ItemRow(item: item, showRoom: true)
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.rpCard)
    }
}
