import Foundation

/// Claim Readiness: one 0–100 number for "would this record hold up in a claim?", built from the record
/// itself, plus the steps that would raise it, biggest gain first.
///
/// Points: rooms recorded 30, items named and valued 15, proof behind the value 25 (weighted by value, so
/// the refrigerator matters more than the lamp), photos 15, a current copy off the phone 10, added to in
/// the last six months 5.
struct Readiness {
    struct Part: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let earned: Double
        let possible: Double
        let detail: String
        var fraction: Double { possible > 0 ? min(1, earned / possible) : 0 }
    }

    enum Action {
        case scan(Room)
        case item(Item)
        case review
        case export
        case pickRoomToScan
        case addRoom
    }

    struct Step: Identifiable {
        let id: String
        let title: String
        let detail: String
        let symbol: String
        let gain: Int
        let action: Action
    }

    let score: Int
    let parts: [Part]
    let steps: [Step]

    var next: Step? { steps.first }

    var headline: String {
        switch score {
        case 0: return "Not started"
        case ..<40: return "Getting started"
        case ..<70: return "Taking shape"
        case ..<90: return "Almost claim-ready"
        default: return "Claim-ready"
        }
    }

    init(home: Home, now: Date = Date(), legacyExported: Bool = UserDefaults.standard.bool(forKey: "rp.exportedOnce")) {
        let rooms = home.sortedRooms
        let items = home.allItems
        let total = items.reduce(0) { $0 + $1.totalValue }
        let recorded = rooms.filter { !$0.items.isEmpty }
        let valued = items.filter { !$0.needsDetails }
        let provenValue = items.filter { $0.hasProof }.reduce(0) { $0 + $1.totalValue }
        let photographed = items.filter { !$0.photos.isEmpty }
        let lastAdded = home.lastAddedAt
        let day: TimeInterval = 86400

        // 1. Rooms recorded
        let roomsEarned = rooms.isEmpty ? 0 : 30 * Double(recorded.count) / Double(rooms.count)
        // 2. Named and valued
        let valuesEarned = items.isEmpty ? 0 : 15 * Double(valued.count) / Double(items.count)
        // 3. Proof, weighted by value
        let proofEarned = total > 0 ? 25 * provenValue / total : 0
        // 4. Photos
        let photosEarned = items.isEmpty ? 0 : 15 * Double(photographed.count) / Double(items.count)
        // 5. A current copy off the phone
        var copyEarned = 0.0
        var newerThanCopy = 0
        var copyDetail = "Not saved anywhere else yet"
        if !items.isEmpty {
            if let last = home.lastExportedAt {
                newerThanCopy = items.filter { $0.createdAt > last }.count
                copyEarned = newerThanCopy == 0 ? 10 : 5
                copyDetail = newerThanCopy == 0
                    ? "Saved \(last.formatted(.dateTime.month(.abbreviated).day()))"
                    : "\(newerThanCopy) newer item\(newerThanCopy == 1 ? "" : "s") not in it"
            } else if legacyExported {
                copyEarned = 5
                copyDetail = "Saved once; make a fresh copy"
            }
        }
        // 6. Kept up to date
        let freshEarned: Double = {
            guard let lastAdded else { return 0 }
            return now.timeIntervalSince(lastAdded) < 183 * day ? 5 : 0
        }()

        let sum = roomsEarned + valuesEarned + proofEarned + photosEarned + copyEarned + freshEarned
        score = items.isEmpty ? 0 : max(0, min(100, Int(sum.rounded())))

        parts = [
            Part(id: "rooms", title: "Rooms recorded", symbol: "square.split.2x2.fill",
                 earned: roomsEarned, possible: 30,
                 detail: "\(recorded.count) of \(rooms.count)"),
            Part(id: "proof", title: "Proof behind the value", symbol: "checkmark.seal.fill",
                 earned: proofEarned, possible: 25,
                 detail: "\(Money.short(provenValue)) of \(Money.short(total))"),
            Part(id: "values", title: "Named and valued", symbol: "tag.fill",
                 earned: valuesEarned, possible: 15,
                 detail: "\(valued.count) of \(items.count) items"),
            Part(id: "photos", title: "Photos", symbol: "photo.fill",
                 earned: photosEarned, possible: 15,
                 detail: "\(photographed.count) of \(items.count) items"),
            Part(id: "copy", title: "Copy off this phone", symbol: "icloud.and.arrow.up.fill",
                 earned: copyEarned, possible: 10, detail: copyDetail),
            Part(id: "fresh", title: "Kept up to date", symbol: "clock.arrow.circlepath",
                 earned: freshEarned, possible: 5,
                 detail: lastAdded.map { "Last added \($0.formatted(.relative(presentation: .named)))" } ?? "Nothing added yet")
        ]

        // Steps, each with the points it would add.
        var out: [Step] = []
        func points(_ value: Double) -> Int { max(1, Int(value.rounded())) }

        if rooms.isEmpty {
            out.append(Step(id: "add-room", title: "Add your rooms",
                            detail: "Pick the rooms in your home, then film each one.",
                            symbol: "plus.square.fill", gain: 30, action: .addRoom))
        } else {
            let perRoom = 30 / Double(rooms.count)
            for room in rooms where room.items.isEmpty {
                out.append(Step(id: "film-\(room.order)-\(room.name)",
                                title: "Film the \(room.name.lowercased())",
                                detail: "Not recorded yet. One slow walkthrough adds everything in it.",
                                symbol: room.symbol, gain: points(perRoom), action: .scan(room)))
            }
        }

        let unproven = items.filter { !$0.hasProof && $0.totalValue > 0 }.sorted { $0.totalValue > $1.totalValue }
        // Point at a single thing that can carry a serial or receipt, not an estimate like "Clothing".
        let provable = unproven.first { !$0.notes.localizedCaseInsensitiveContains("estimated") && $0.quantity < 10 }
        if let top = provable ?? unproven.first, total > 0 {
            out.append(Step(id: "proof-top",
                            title: "Add proof: \(top.displayName)",
                            detail: "\(Money.string(top.totalValue)) with no serial or receipt yet. Either one proves it; it takes seconds.",
                            symbol: "barcode.viewfinder", gain: points(25 * top.totalValue / total), action: .item(top)))
            if unproven.count > 1 {
                let rest = unproven.filter { $0 !== top }.reduce(0) { $0 + $1.totalValue }
                out.append(Step(id: "proof-rest",
                                title: "Prove \(unproven.count - 1) more item\(unproven.count == 2 ? "" : "s")",
                                detail: "\(Money.string(rest)) is backed by nothing yet. Most valuable first.",
                                symbol: "checkmark.seal", gain: points(25 * rest / total), action: .review))
            }
        }

        let unvalued = items.filter { $0.needsDetails }
        if !unvalued.isEmpty, !items.isEmpty {
            out.append(Step(id: "values",
                            title: unvalued.count == 1 ? "Name and value 1 item" : "Name and value \(unvalued.count) items",
                            detail: "A claim pays on value, so these count as $0 until they have one.",
                            symbol: "tag", gain: points(15 * Double(unvalued.count) / Double(items.count)),
                            action: unvalued.count == 1 ? .item(unvalued[0]) : .review))
        }

        let noPhoto = items.filter { $0.photos.isEmpty }.sorted { $0.totalValue > $1.totalValue }
        if let first = noPhoto.first, !items.isEmpty {
            out.append(Step(id: "photos",
                            title: noPhoto.count == 1 ? "Add a photo of \(first.displayName)" : "Add photos to \(noPhoto.count) items",
                            detail: "A photo shows the adjuster it was really there. Start with \(first.displayName).",
                            symbol: "camera.fill", gain: points(15 * Double(noPhoto.count) / Double(items.count)),
                            action: .item(first)))
        }

        if !items.isEmpty && copyEarned < 10 {
            out.append(Step(id: "copy",
                            title: copyEarned > 0 ? "Update your saved copy" : "Save a copy off your phone",
                            detail: copyEarned > 0 && newerThanCopy > 0
                                ? "\(newerThanCopy) item\(newerThanCopy == 1 ? " was" : "s were") added after your last copy."
                                : "Email the PDF to yourself or keep it in iCloud.",
                            symbol: "square.and.arrow.up", gain: Int(10 - copyEarned), action: .export))
        }

        if let lastAdded, now.timeIntervalSince(lastAdded) >= 183 * day {
            out.append(Step(id: "fresh", title: "Add what's new",
                            detail: "Nothing added since \(lastAdded.formatted(.dateTime.month(.wide).year())). Bought anything since?",
                            symbol: "sparkles", gain: 5, action: .pickRoomToScan))
        }

        // Biggest gain first; equal gains keep their order above.
        steps = out.enumerated()
            .sorted { $0.element.gain != $1.element.gain ? $0.element.gain > $1.element.gain : $0.offset < $1.offset }
            .map { $0.element }
    }
}
