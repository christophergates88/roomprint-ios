import SwiftUI
import SwiftData
import UIKit

/// One room: its value and how complete it is, the items (filter, move, duplicate), things often missed,
/// and Scan / Snap / Add always in reach.
struct RoomDetailView: View {
    @Bindable var room: Room
    @Environment(\.modelContext) private var context
    @Environment(ProStore.self) private var store
    @Environment(ScanStore.self) private var scans
    @Environment(\.dismiss) private var dismiss

    enum Filter: String, CaseIterable, Identifiable {
        case newest = "Newest"
        case value = "Most valuable"
        case needsProof = "Needs proof"
        var id: String { rawValue }
    }

    @State private var filter: Filter = .newest
    @State private var editingItem: Item?
    @State private var addingItem = false
    @State private var snapping = false
    @State private var scanning = false
    @State private var showScanCredits = false
    @State private var showPaywall = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmDelete = false
    @State private var demoOpened = false

    var body: some View {
        Group {
            if room.items.isEmpty {
                emptyState
            } else {
                itemList
            }
        }
        .background(Color.rpGround.ignoresSafeArea())
        .navigationTitle(room.name)
        .navigationBarTitleDisplayMode(.large)
        .safeAreaInset(edge: .bottom) { actionBar }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Rename room", systemImage: "pencil") {
                        newName = room.name
                        renaming = true
                    }
                    Button("Delete room", systemImage: "trash", role: .destructive) {
                        confirmDelete = true
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel("More")
            }
        }
        .sheet(item: $editingItem) { item in
            ItemEditorView(room: item.room ?? room, item: item)
        }
        .sheet(isPresented: $addingItem) {
            ItemEditorView(room: room, item: nil)
        }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(isPresented: $showScanCredits) { ScanCreditsView() }
        .fullScreenCover(isPresented: $scanning) { ScanView(room: room) }
        .onAppear {
            // Screenshot/demo mode: open the scan screens on their own.
            if Demo.isOn && !demoOpened && ["review", "scan", "working"].contains(Demo.screen) {
                demoOpened = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { scanning = true }
            }
        }
        .fullScreenCover(isPresented: $snapping) {
            CaptureView(title: room.name, mode: .multi) { image in
                addSnap(image)
            }
        }
        .alert("Rename room", isPresented: $renaming) {
            TextField("Room name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if !newName.trimmed.isEmpty { room.name = newName.trimmed }
            }
        }
        .confirmationDialog("Delete \(room.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete room and its items", role: .destructive) {
                let doomed = room
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    context.delete(doomed)
                }
            }
        } message: {
            Text("This removes \(room.items.count) items and their photos. It can't be undone.")
        }
    }

    // MARK: Pieces

    private var shownItems: [Item] {
        switch filter {
        case .newest: return room.sortedItems
        case .value: return room.items.sorted { $0.totalValue > $1.totalValue }
        case .needsProof: return room.items.filter { !$0.hasProof }.sorted { $0.totalValue > $1.totalValue }
        }
    }

    private var otherRooms: [Room] {
        (room.home?.sortedRooms ?? []).filter { $0.persistentModelID != room.persistentModelID }
    }

    private var itemList: some View {
        List {
            Section {
                RoomHeader(room: room)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                Picker("Show", selection: $filter) {
                    ForEach(Filter.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
            }

            Section {
                if shownItems.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.rpProof)
                        Text("Everything in this room has proof.")
                            .font(.subheadline)
                    }
                    .padding(.vertical, 6)
                    .listRowBackground(Color.rpCard)
                }
                ForEach(shownItems) { item in
                    Button {
                        editingItem = item
                    } label: {
                        ItemRow(item: item)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.rpCard)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            withAnimation { context.delete(item) }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .contextMenu {
                        Button("Edit", systemImage: "pencil") { editingItem = item }
                        if !otherRooms.isEmpty {
                            Menu("Move to", systemImage: "arrow.right.square") {
                                ForEach(otherRooms) { other in
                                    Button(other.name, systemImage: other.symbol) { move(item, to: other) }
                                }
                            }
                        }
                        Button("Duplicate", systemImage: "plus.square.on.square") { duplicate(item) }
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            withAnimation { context.delete(item) }
                        }
                    }
                }
            } footer: {
                Text("Touch and hold an item to move it to another room or duplicate it.")
            }

            // Cameras miss what's in drawers and cabinets. One tap adds a typical estimate to adjust.
            let missed = MissedItem.suggestions(for: room)
            if !missed.isEmpty {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(missed) { suggestion in
                                Button {
                                    addMissed(suggestion)
                                } label: {
                                    HStack(spacing: 8) {
                                        ItemArt(data: nil, name: suggestion.name, size: 30)
                                        VStack(alignment: .leading, spacing: 0) {
                                            Text(suggestion.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(Color.primary)
                                            Text("about \(Money.string(suggestion.value))")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Image(systemName: "plus.circle.fill")
                                            .foregroundStyle(Color.accentColor)
                                    }
                                    .padding(.leading, 6)
                                    .padding(.trailing, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.rpCard, in: Capsule())
                                    .overlay(Capsule().strokeBorder(Color.rpHairline, lineWidth: 1))
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
                } header: {
                    Text("Often missed here")
                        .textCase(nil)
                } footer: {
                    Text("Drawers and cupboards don't show on camera. Tap to add a typical value, then adjust it.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 20, for: .scrollContent)
    }

    private var emptyState: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 16) {
                    ViewfinderArt(symbol: room.symbol)
                        .frame(height: 220)
                    SpecLabel("Not filmed yet", color: Color.rpPaper.opacity(0.65))
                    Text("Film the \(room.name.lowercased()) once.\nWe'll list what's in it.")
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Walk slowly, pause on labels of anything expensive, and approve the list before anything is saved.")
                        .font(.subheadline)
                        .foregroundStyle(Color.rpPaper.opacity(0.78))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
                .inkSurface()

                let missed = MissedItem.suggestions(for: room)
                if !missed.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        SpecLabel("Or start with what's usually here")
                        ForEach(missed.prefix(4)) { suggestion in
                            Button { addMissed(suggestion) } label: {
                                HStack(spacing: 12) {
                                    ItemArt(data: nil, name: suggestion.name, size: 40)
                                    Text(suggestion.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Color.primary)
                                    Spacer()
                                    Text("about \(Money.string(suggestion.value))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Image(systemName: "plus.circle.fill")
                                        .foregroundStyle(Color.accentColor)
                                }
                                .card(padding: 12, radius: 16)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                }
            }
            .padding(18)
        }
    }

    private var actionBar: some View {
        HStack(spacing: 12) {
            circleButton("camera.fill", label: "Snap one item", action: startSnap)
            Button(action: startScan) {
                HStack(spacing: 10) {
                    RecordDot(size: 20)
                    Text(room.items.isEmpty ? "Scan this room" : "Scan again")
                }
            }
            .buttonStyle(SignalButtonStyle())
            circleButton("plus", label: "Add an item by hand", action: startAdd)
        }
        .padding(.horizontal, 18)
        .padding(.top, 20)
        .padding(.bottom, 6)
        .background(BottomFade())
    }

    private func circleButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.headline)
                .foregroundStyle(Color.primary)
                .frame(width: 54, height: 54)
                .background(Color.rpCard, in: Circle())
                .overlay(Circle().strokeBorder(Color.rpHairline, lineWidth: 1))
                .shadow(color: .black.opacity(0.08), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(label)
    }

    // MARK: Actions

    private var canAddItem: Bool {
        if store.isPro { return true }
        let count = (try? context.fetchCount(FetchDescriptor<Item>())) ?? 0
        return count < AppConfig.freeItemLimit
    }

    private func startScan() {
        if scans.canScan { scanning = true } else { showScanCredits = true }
    }

    private func startSnap() {
        if canAddItem { snapping = true } else { showPaywall = true }
    }

    private func startAdd() {
        if canAddItem { addingItem = true } else { showPaywall = true }
    }

    private func move(_ item: Item, to other: Room) {
        withAnimation { item.room = other }
        Haptics.success()
    }

    private func duplicate(_ item: Item) {
        guard canAddItem else {
            showPaywall = true
            return
        }
        let copy = Item()
        copy.name = item.name
        copy.brand = item.brand
        copy.modelNumber = item.modelNumber
        copy.quantity = item.quantity
        copy.unitValue = item.unitValue
        copy.purchasePrice = item.purchasePrice
        copy.purchaseDate = item.purchaseDate
        copy.notes = item.notes
        // A serial number and receipt belong to one unit, so the copy starts without them.
        context.insert(copy)
        copy.room = room
        for photo in item.sortedPhotos where photo.kind == PhotoKind.item.rawValue {
            let picture = ItemPhoto(data: photo.data, thumb: photo.thumb, kind: .item)
            context.insert(picture)
            picture.item = copy
        }
        Haptics.tap()
    }

    /// Adds a commonly forgotten thing with a starting estimate the owner can correct.
    private func addMissed(_ suggestion: MissedItem) {
        guard canAddItem else {
            showPaywall = true
            return
        }
        let item = Item()
        item.name = suggestion.name
        item.unitValue = suggestion.value
        item.notes = "Estimated total"
        context.insert(item)
        item.room = room
        Haptics.tap()
    }

    /// Saves one snapped photo as a new item. Returns false to stop the camera.
    private func addSnap(_ image: UIImage) -> Bool {
        guard canAddItem else {
            snapping = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showPaywall = true }
            return false
        }
        guard let pair = image.storagePair() else { return true }
        let item = Item()
        context.insert(item)
        item.room = room
        let photo = ItemPhoto(data: pair.data, thumb: pair.thumb, kind: .item)
        context.insert(photo)
        photo.item = item
        return true
    }
}

/// The room's value and how complete it is.
struct RoomHeader: View {
    let room: Room
    @State private var shownValue: Double = 0
    @State private var shownComplete: Double = 0

    var body: some View {
        let missingProof = room.items.filter { !$0.hasProof }.count
        let withPhotos = room.items.filter { !$0.photos.isEmpty }.count
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    SpecLabel("Room value", color: Color.rpPaper.opacity(0.62))
                    Text(Money.string(shownValue))
                        .font(.rpNumber(34))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: shownValue))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(room.itemCount == 1 ? "1 item" : "\(room.itemCount) items")
                        .font(.subheadline)
                        .foregroundStyle(Color.rpPaper.opacity(0.72))
                }
                Spacer()
                ZStack {
                    ProgressRing(progress: shownComplete, lineWidth: 7,
                                 tint: readinessTint(Int(room.completeness * 100)))
                    Text("\(Int((shownComplete * 100).rounded()))%")
                        .font(.rpNumber(17))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: shownComplete))
                }
                .frame(width: 66, height: 66)
            }
            HStack(spacing: 6) {
                StatusChip(text: "\(room.provenCount) proven", symbol: "checkmark.seal.fill", kind: .onInk)
                if missingProof > 0 {
                    StatusChip(text: "\(missingProof) need proof", kind: .onInk)
                }
                StatusChip(text: "\(withPhotos) photos", symbol: "photo", kind: .onInk)
                Spacer(minLength: 0)
            }
        }
        .padding(18)
        .inkSurface(radius: 24)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .onAppear(perform: animate)
        .onChange(of: room.totalValue) { animate() }
        .onChange(of: room.completeness) { animate() }
    }

    private func animate() {
        withAnimation(.spring(duration: 1.0, bounce: 0.15)) {
            shownValue = room.totalValue
            shownComplete = room.completeness
        }
    }
}

struct ItemRow: View {
    let item: Item
    var showRoom = false

    var body: some View {
        HStack(spacing: 14) {
            ItemArt(data: item.coverThumb, name: item.name, size: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayName)
                    .font(.headline)
                    .foregroundStyle(item.name.trimmed.isEmpty ? Color.secondary : Color.primary)
                    .lineLimit(1)
                if item.needsDetails {
                    Text("Add a name and value")
                        .font(.subheadline)
                        .foregroundStyle(Color.rpCaution)
                } else if showRoom, let room = item.room {
                    Text([room.name, item.detailLine].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if !item.detailLine.isEmpty {
                    Text(item.detailLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if !item.hasProof {
                    Text("No serial or receipt yet")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 5) {
                Text(Money.string(item.totalValue))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                HStack(spacing: 4) {
                    if item.quantity > 1 {
                        Text("×\(item.quantity)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if item.isClaimed {
                        Image(systemName: "flame.fill")
                            .font(.caption)
                            .foregroundStyle(Color.rpSignal)
                            .accessibilityLabel("On the claim list")
                    }
                    if item.hasProof {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.caption)
                            .foregroundStyle(Color.rpProof)
                            .accessibilityLabel("Has proof")
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
