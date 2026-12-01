import SwiftUI
import SwiftData
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// The AI room scan: film a walkthrough (or pick a video), the phone pulls frames and reads labels,
/// the scan service names and values the items, and you approve the list.
struct ScanView: View {
    @Bindable var room: Room
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(ScanStore.self) private var scans

    private enum Phase: Equatable {
        case consent
        case start
        case working(ScanStage)
        case review
        case failed(String)
    }

    @State private var phase: Phase = .start
    @State private var recording = false
    @State private var pickedVideo: PhotosPickerItem?
    @State private var frames: [ScanFrame] = []
    @State private var items: [ScanItem] = []
    @State private var workTask: Task<Void, Never>?
    @State private var showCredits = false
    /// Small copies of the frames being sent, shown while the scan works.
    @State private var previews: [UIImage] = []
    @State private var frameCount = 0

    init(room: Room) {
        _room = Bindable(room)
        if Demo.isOn {
            // Screenshot/demo mode opens straight on a finished scan of this room.
            if Demo.screen == "review" {
                _frames = State(initialValue: Demo.scanFrames())
                _items = State(initialValue: Demo.scanItems())
                _phase = State(initialValue: .review)
            } else if Demo.screen == "working" {
                let samples = Demo.scanFrames().compactMap { $0.image?.resized(maxSide: 220) }
                _previews = State(initialValue: samples + samples)
                _frameCount = State(initialValue: 38)
                _phase = State(initialValue: .working(.waiting))
            }
        } else if !UserDefaults.standard.bool(forKey: AppConfig.aiConsentKey) {
            // Nothing leaves the phone until the person has said yes to the AI scan.
            _phase = State(initialValue: .consent)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .consent:
                    AIConsentView(onAllow: {
                        scans.setAIConsent(true)
                        phase = .start
                    }, onDecline: {
                        dismiss()
                    })
                case .start:
                    startScreen
                case .working(let stage):
                    workingScreen(stage)
                case .review:
                    ScanReviewView(room: room, frames: frames, items: $items, onApprove: approve, onRescan: reset)
                case .failed(let text):
                    failedScreen(text)
                }
            }
            .background(Color.rpGround)
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(phase == .review ? "Discard" : "Cancel") {
                        workTask?.cancel()
                        dismiss()
                    }
                }
            }
        }
        .interactiveDismissDisabled(isWorking)
        .onAppear {
            if !scans.aiConsent && phase == .start && !Demo.isOn { phase = .consent }
        }
        .sheet(isPresented: $showCredits) { ScanCreditsView() }
        // The upload runs in the foreground, so keep the screen awake until the list is back.
        .onChange(of: isWorking, initial: true) { _, working in
            UIApplication.shared.isIdleTimerDisabled = working
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .fullScreenCover(isPresented: $recording) {
            VideoRecorder { url in
                recording = false
                if let url { start(with: url) }
            }
            .ignoresSafeArea()
        }
        .onChange(of: pickedVideo) { _, item in
            guard let item else { return }
            pickedVideo = nil
            phase = .working(.reading)
            workTask = Task {
                do {
                    guard let movie = try await item.loadTransferable(type: PickedMovie.self) else {
                        throw ScanError.noFrames
                    }
                    start(with: movie.url)
                } catch {
                    phase = .failed("That video couldn't be opened. Try another one or record a new walkthrough.")
                }
            }
        }
    }

    private var isWorking: Bool {
        if case .working = phase { return true }
        return false
    }

    private var navigationTitle: String {
        switch phase {
        case .consent: return "Before you scan"
        case .review: return "Review \(room.name)"
        default: return "Scan \(room.name)"
        }
    }

    // MARK: Screens

    private var startScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ViewfinderArt(symbol: room.symbol)
                    .frame(height: 250)
                    .background(LinearGradient(colors: [.rpInk, .rpInkDeep], startPoint: .top, endPoint: .bottom))
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 6) {
                            Circle().fill(Color.rpSignal).frame(width: 7, height: 7)
                            SpecLabel("Scan · \(room.name)", color: Color.rpPaper.opacity(0.8))
                        }
                        .padding(18)
                    }

                Text("Film the room once.\nWe list what's in it.")
                    .font(.title.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 14) {
                    tip("figure.walk", "Walk slowly", "Phone steady, all the way around the room. 30 seconds to 3 minutes.")
                    tip("tag.fill", "Pause on labels", "Of anything expensive, so the model and serial number get read.")
                    tip("checkmark.circle.fill", "Approve the list", "Nothing is saved until you say so. Roomprint doesn't keep the frames.")
                }
                .card()

                HStack(spacing: 10) {
                    Image(systemName: "ticket.fill")
                        .foregroundStyle(Color.accentColor)
                    Text(scans.isDeveloperBuild ? scans.balanceLine : "Each scan uses 1 room scan. \(scans.balanceLine).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                }
                .card(padding: 12, radius: 16)

                Button("Get more room scans") { showCredits = true }
                    .font(.footnote.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .padding(18)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                Button {
                    if scans.canScan { recording = true } else { showCredits = true }
                } label: {
                    HStack(spacing: 10) {
                        RecordDot(size: 22, pulsing: true)
                        Text("Record a walkthrough")
                    }
                }
                .buttonStyle(SignalButtonStyle())

                if scans.canScan {
                    PhotosPicker(selection: $pickedVideo, matching: .videos) {
                        Label("Use a video from Photos", systemImage: "photo.on.rectangle")
                    }
                    .buttonStyle(SoftButtonStyle())
                } else {
                    Button {
                        showCredits = true
                    } label: {
                        Label("Get room scans", systemImage: "cart")
                    }
                    .buttonStyle(SoftButtonStyle())
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .padding(.bottom, 8)
            .background(Color.rpGround.opacity(0.94))
        }
    }

    private func workingScreen(_ stage: ScanStage) -> some View {
        ScrollView {
            VStack(spacing: 22) {
                ZStack {
                    if !previews.isEmpty {
                        FrameMosaic(images: previews)
                    }
                    ViewfinderArt(symbol: previews.isEmpty ? room.symbol : "")
                }
                .frame(height: 300)
                .frame(maxWidth: .infinity)
                .background(LinearGradient(colors: [.rpInk, .rpInkDeep], startPoint: .top, endPoint: .bottom))
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    if !previews.isEmpty {
                        SpecLabel("\(frameCount) sharp frames", color: Color.rpPaper.opacity(0.85))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.35), in: Capsule())
                            .padding(14)
                    }
                }

                VStack(spacing: 6) {
                    Text(stage.title)
                        .font(.title3.weight(.bold))
                        .contentTransition(.opacity)
                    Text(stage.detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .animation(.snappy, value: stage)

                ScanStageList(stage: stage)
                    .card()

                if case .waiting = stage {
                    Text("Keep Roomprint open. The screen stays awake until the list is back.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(18)
        }
    }

    private func failedScreen(_ text: String) -> some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color.rpCaution)
                .frame(width: 84, height: 84)
                .background(Color.rpCaution.opacity(0.13), in: Circle())
            Text("Scan didn't finish")
                .font(.title2.weight(.bold))
            Text(text)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Text("No room scan was used.")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.rpProof)
            Spacer()
            Button("Try again") { reset() }
                .buttonStyle(InkButtonStyle())
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tip(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 34, height: 34)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Work

    private func start(with url: URL) {
        workTask?.cancel()
        guard scans.aiConsent else {
            try? FileManager.default.removeItem(at: url)
            phase = .consent
            return
        }
        guard scans.canScan else {
            try? FileManager.default.removeItem(at: url)
            phase = .start
            showCredits = true
            return
        }
        phase = .working(.reading)
        let roomName = room.name
        let device = scans.deviceID
        workTask = Task {
            do {
                let picked = try await ScanService.extractFrames(from: url) { stage in phase = .working(stage) }
                try Task.checkCancellation()
                frameCount = picked.count
                let step = max(1, picked.count / 16)
                var small: [UIImage] = []
                for frame in stride(from: 0, to: picked.count, by: step).prefix(16).map({ picked[$0] }) {
                    autoreleasepool {
                        if let image = frame.image?.resized(maxSide: 220) { small.append(image) }
                    }
                }
                withAnimation(.easeOut(duration: 0.5)) { previews = small }
                let labeled = await ScanService.readLabels(picked) { stage in phase = .working(stage) }
                try Task.checkCancellation()
                let response = try await ScanService.upload(room: roomName, frames: labeled, deviceID: device) { stage in
                    phase = .working(stage)
                }
                try Task.checkCancellation()
                frames = labeled
                items = response.items
                if items.isEmpty {
                    phase = .failed("Nothing recognizable was found in that video, so no scan was used. Try again with more light, moving slowly.")
                } else {
                    // A finished list costs one scan, kept or not. Failed or empty scans are free.
                    scans.consumeScan()
                    Haptics.success()
                    phase = .review
                }
            } catch is CancellationError {
                // dismissed
            } catch {
                phase = .failed(error.localizedDescription)
            }
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func reset() {
        workTask?.cancel()
        frames = []
        items = []
        previews = []
        frameCount = 0
        phase = .start
    }

    /// Saves the approved items into the room, with the best frame as each item's photo.
    private func approve() {
        for scanItem in items {
            let item = Item()
            item.name = scanItem.name
            item.brand = scanItem.brand
            item.modelNumber = scanItem.model
            item.serial = scanItem.serial
            item.quantity = max(1, scanItem.quantity)
            item.unitValue = Double(max(0, scanItem.value))
            var notes: [String] = []
            if !scanItem.notes.isEmpty { notes.append(scanItem.notes) }
            if scanItem.confidence == "low" { notes.append("AI scan: low confidence, please check.") }
            item.notes = notes.joined(separator: " ")
            context.insert(item)
            item.room = room
            let frameIndex = min(max(0, scanItem.frame), max(0, frames.count - 1))
            if frames.indices.contains(frameIndex) {
                // Decode one frame, make its photo, let the bitmap go before the next item.
                let pair = autoreleasepool { frames[frameIndex].image?.storagePair() }
                if let pair {
                    let photo = ItemPhoto(data: pair.data, thumb: pair.thumb, kind: .item)
                    context.insert(photo)
                    photo.item = item
                }
            }
        }
        Haptics.success()
        dismiss()
    }
}

// MARK: - Video recorder (system camera, video mode)

struct VideoRecorder: UIViewControllerRepresentable {
    let onFinish: (URL?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            picker.sourceType = .camera
            picker.mediaTypes = [UTType.movie.identifier]
            picker.cameraCaptureMode = .video
            picker.videoQuality = .typeHigh
            picker.videoMaximumDuration = 240
            picker.cameraDevice = .rear
        } else {
            picker.sourceType = .photoLibrary
            picker.mediaTypes = [UTType.movie.identifier]
        }
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (URL?) -> Void
        init(onFinish: @escaping (URL?) -> Void) { self.onFinish = onFinish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let url = info[.mediaURL] as? URL
            onFinish(url)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(nil)
        }
    }
}

// MARK: - A video chosen from Photos, copied to a temp file

struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent("scan-\(UUID().uuidString)")
                .appendingPathExtension(received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: received.file, to: dest)
            return PickedMovie(url: dest)
        }
    }
}

// MARK: - Working pieces

/// A grid of the frames being sent.
struct FrameMosaic: View {
    let images: [UIImage]

    var body: some View {
        GeometryReader { proxy in
            let columns = 4
            let side = proxy.size.width / CGFloat(columns)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: 0), count: columns), spacing: 0) {
                ForEach(images.indices, id: \.self) { index in
                    Image(uiImage: images[index])
                        .resizable()
                        .scaledToFill()
                        .frame(width: side, height: side)
                        .clipped()
                        .opacity(0.55)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The four stages of a scan, ticked off as they finish.
struct ScanStageList: View {
    let stage: ScanStage

    private var current: Int {
        switch stage {
        case .reading, .extracting: return 0
        case .readingLabels: return 1
        case .uploading: return 2
        case .waiting: return 3
        }
    }

    private var progressText: String? {
        switch stage {
        case .extracting(let done, let total), .readingLabels(let done, let total):
            return total > 0 ? "\(done)/\(total)" : nil
        default:
            return nil
        }
    }

    private let titles = ["Pick sharp frames", "Read labels on the phone", "Send still frames", "Identify items and values"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(titles.indices, id: \.self) { index in
                HStack(spacing: 12) {
                    Group {
                        if index < current {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.rpProof)
                        } else if index == current {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "circle")
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .frame(width: 22)
                    Text(titles[index])
                        .font(.subheadline.weight(index == current ? .semibold : .regular))
                        .foregroundStyle(index > current ? Color.secondary : Color.primary)
                    Spacer()
                    if index == current, let progressText {
                        Text(progressText)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .animation(.snappy, value: current)
    }
}
