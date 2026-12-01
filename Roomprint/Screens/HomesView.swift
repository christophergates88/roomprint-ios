import SwiftUI
import SwiftData
import UIKit

/// The app's root. Opens straight into the home that was open last; homes are switched from its title.
struct HomesView: View {
    @Environment(ProStore.self) private var store
    @Environment(\.modelContext) private var context
    @Query(sort: \Home.createdAt) private var homes: [Home]
    @AppStorage("rp.currentHome") private var currentKey = ""
    @State private var path = NavigationPath()
    @State private var showNewHome = false
    @State private var showPaywall = false
    /// A home being deleted: hidden at once, removed a moment later so no screen reads it after it's gone.
    @State private var hiddenKey: String?
    @State private var demoRouted = false

    private var visibleHomes: [Home] { homes.filter { $0.key != hiddenKey } }

    private var current: Home? {
        visibleHomes.first { $0.key == currentKey } ?? visibleHomes.first
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if let home = current {
                    HomeDetailView(home: home,
                                   homes: visibleHomes,
                                   onSwitch: switchTo,
                                   onAddHome: addHome,
                                   onDelete: delete)
                        .id(home.key)
                } else {
                    WelcomeHomeView { showNewHome = true }
                }
            }
            .navigationDestination(for: Room.self) { room in
                RoomDetailView(room: room)
            }
        }
        .sheet(isPresented: $showNewHome) {
            NewHomeSheet { home in
                currentKey = home.key
                path = NavigationPath()
            }
        }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .onChange(of: homes.count, initial: true) { _, _ in routeDemo() }
    }

    private func switchTo(_ home: Home) {
        Haptics.light()
        path = NavigationPath()
        withAnimation(.snappy) { currentKey = home.key }
    }

    private func addHome() {
        if !store.isPro && homes.count >= AppConfig.freeHomeLimit {
            showPaywall = true
        } else {
            showNewHome = true
        }
    }

    private func delete(_ home: Home) {
        path = NavigationPath()
        hiddenKey = home.key
        if let other = visibleHomes.first(where: { $0.key != home.key }) { currentKey = other.key }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            context.delete(home)
            try? context.save()
            hiddenKey = nil
        }
    }

    /// Screenshot/demo mode: open the screen named by the -RPScreen launch argument.
    private func routeDemo() {
        guard Demo.isOn, !demoRouted, let home = current else { return }
        demoRouted = true
        switch Demo.screen {
        case "room", "scan", "review", "working", "empty-room":
            let name = Demo.screen == "empty-room" ? "Bathroom" : "Kitchen"
            if let room = home.sortedRooms.first(where: { $0.name == name }) ?? home.sortedRooms.first {
                path.append(room)
            }
        default:
            break
        }
    }
}

/// No homes yet (or the last one was deleted).
struct WelcomeHomeView: View {
    var onAdd: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 18) {
                    LogoMark(size: 64)
                    SpecLabel("Your home record", color: Color.rpPaper.opacity(0.7))
                    Text("Everything you own,\nready for a claim.")
                        .font(.system(.largeTitle, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Add your home and its rooms, then film each room. Roomprint lists what's in it, with values, and keeps it private on this iPhone.")
                        .font(.body)
                        .foregroundStyle(Color.rpPaper.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: onAdd) {
                        Label("Add your home", systemImage: "house.fill")
                    }
                    .buttonStyle(SignalButtonStyle())
                    .padding(.top, 6)
                }
                .padding(24)
                .inkSurface()

                VStack(alignment: .leading, spacing: 16) {
                    howRow("1", "Pick your rooms", "Living room, kitchen, garage — whatever you have.")
                    howRow("2", "Film each room", "A slow 30-second walkthrough. You approve every item.")
                    howRow("3", "Keep a copy", "A claim-ready PDF you can email or save to iCloud.")
                }
                .card(padding: 20)
            }
            .padding(18)
        }
        .background(Color.rpGround.ignoresSafeArea())
        .navigationTitle("Roomprint")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func howRow(_ number: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(number)
                .font(.subheadline.weight(.bold).monospaced())
                .foregroundStyle(Color.accentColor)
                .frame(width: 30, height: 30)
                .background(Color.accentColor.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

/// Create a home and pick its starting rooms.
struct NewHomeSheet: View {
    var onCreated: (Home) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var address = ""
    @State private var selected: Set<String> = Set(RoomPreset.starter)
    @FocusState private var nameFocused: Bool

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 10) {
                        SpecLabel("Name")
                        TextField("Our house", text: $name)
                            .font(.title2.weight(.semibold))
                            .focused($nameFocused)
                            .submitLabel(.next)
                            .padding(14)
                            .background(Color.rpCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        TextField("Address (optional)", text: $address)
                            .textContentType(.fullStreetAddress)
                            .padding(14)
                            .background(Color.rpCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            SpecLabel("Rooms")
                            Spacer()
                            SpecLabel("\(selected.count) selected")
                        }
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(RoomPreset.all) { preset in
                                RoomChip(preset: preset, isOn: selected.contains(preset.name)) {
                                    Haptics.light()
                                    if selected.contains(preset.name) {
                                        selected.remove(preset.name)
                                    } else {
                                        selected.insert(preset.name)
                                    }
                                }
                            }
                        }
                        Text("You can add, rename or remove rooms any time.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(18)
            }
            .background(Color.rpGround.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                Button(action: create) {
                    Text(selected.isEmpty ? "Create home" : "Create home with \(selected.count) rooms")
                }
                .buttonStyle(InkButtonStyle())
                .padding(.horizontal, 18)
                .padding(.bottom, 8)
            }
            .navigationTitle("New home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func create() {
        let home = Home(name: name.trimmed.isEmpty ? "My home" : name.trimmed, address: address.trimmed)
        context.insert(home)
        var order = 0
        for preset in RoomPreset.all where selected.contains(preset.name) {
            let room = Room(name: preset.name, symbol: preset.symbol, order: order)
            context.insert(room)
            room.home = home
            order += 1
        }
        try? context.save()
        Haptics.success()
        onCreated(home)
        dismiss()
    }
}

struct RoomChip: View {
    let preset: RoomPreset
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: preset.symbol)
                    .frame(width: 22)
                Text(preset.name)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.circle.fill" : "plus.circle")
                    .font(.subheadline)
                    .opacity(isOn ? 1 : 0.45)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .foregroundStyle(isOn ? Color.rpPaper : Color.primary)
            .background(isOn ? Color.rpInk : Color.rpCard,
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isOn ? Color.clear : Color.rpHairline, lineWidth: 1))
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct EditHomeSheet: View {
    @Bindable var home: Home
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $home.name)
                TextField("Address", text: $home.address)
            }
            .scrollContentBackground(.hidden)
            .background(Color.rpGround)
            .navigationTitle("Edit home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        if home.name.trimmed.isEmpty { home.name = "My home" }
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
