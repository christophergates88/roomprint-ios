import SwiftUI
import UIKit

struct ExportView: View {
    let home: Home
    @Environment(ProStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var includePhotos = true
    @State private var usePassword = false
    @State private var password = ""
    @State private var pdfURL: URL?
    @State private var csvURL: URL?
    @State private var showShare = false
    @State private var working = false
    @State private var errorText: String?
    @State private var showPaywall = false
    @State private var preview: IdentifiedURL?

    private enum After { case share, preview }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    row("Items", "\(home.itemCount)")
                    row("Estimated value", Money.string(home.totalValue))
                    row("Need proof", "\(home.needsProofCount)")
                    if home.needsDetailsCount > 0 {
                        Label(home.needsDetailsCount == 1
                              ? "1 item still needs a name or value."
                              : "\(home.needsDetailsCount) items still need a name or value.",
                              systemImage: "exclamationmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                } footer: {
                    if home.needsReviewCount > 0 {
                        Text("You can still export now. To fix these first, tap Done, then tap Review on the home page.")
                    }
                }

                Section {
                    Toggle("Include photos", isOn: $includePhotos)
                    Toggle(isOn: Binding(
                        get: { usePassword },
                        set: { newValue in
                            if newValue && !store.isPro {
                                showPaywall = true
                            } else {
                                usePassword = newValue
                            }
                        })) {
                        HStack {
                            Text("Lock with a password")
                            if !store.isPro { Pill(text: "PRO", color: .accentColor) }
                        }
                    }
                    if usePassword {
                        SecureField("Password", text: $password)
                            .textContentType(.newPassword)
                    }
                    // One button, one plain label. It builds the PDF, then the share
                    // sheet opens on its own — no second tap to figure out.
                    Button {
                        if pdfURL != nil {
                            showShare = true
                        } else {
                            makePDF()
                        }
                    } label: {
                        HStack {
                            Label("Share or save PDF", systemImage: "square.and.arrow.up")
                                .font(.headline)
                            if working {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(working || (usePassword && password.isEmpty) || home.allItems.isEmpty)

                    Button {
                        if let pdfURL {
                            preview = IdentifiedURL(url: pdfURL)
                        } else {
                            makePDF(then: .preview)
                        }
                    } label: {
                        Label("Preview the PDF", systemImage: "doc.text.magnifyingglass")
                    }
                    .disabled(working || (usePassword && password.isEmpty) || home.allItems.isEmpty)
                } header: {
                    Text("PDF record")
                } footer: {
                    Text("Save a copy somewhere outside your home: email it to yourself or put it in Files or iCloud Drive.")
                }

                Section {
                    if store.isPro {
                        if let csvURL {
                            ShareLink(item: csvURL) {
                                Label("Share spreadsheet", systemImage: "square.and.arrow.up")
                            }
                        } else {
                            Button {
                                makeCSV()
                            } label: {
                                Label("Create spreadsheet (CSV)", systemImage: "tablecells")
                            }
                            .disabled(home.allItems.isEmpty)
                        }
                    } else {
                        Button {
                            showPaywall = true
                        } label: {
                            HStack {
                                Label("Spreadsheet export", systemImage: "tablecells")
                                Spacer()
                                Pill(text: "PRO", color: .accentColor)
                            }
                        }
                    }
                } header: {
                    Text("Spreadsheet")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.rpGround.ignoresSafeArea())
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onChange(of: includePhotos) { _, _ in pdfURL = nil }
            .onChange(of: usePassword) { _, _ in pdfURL = nil }
            .onChange(of: password) { _, _ in pdfURL = nil }
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(item: $preview) { file in
                PDFPreviewView(url: file.url, title: "\(home.name) record", password: usePassword ? password : nil)
            }
            .sheet(isPresented: $showShare) {
                if let pdfURL {
                    ActivitySheet(url: pdfURL)
                        .ignoresSafeArea(edges: .bottom)
                }
            }
            .alert("Couldn't export", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorText ?? "")
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private func makePDF(then after: After = .share) {
        working = true
        let report = ReportData(home: home, includePhotos: includePhotos)
        let secret = usePassword ? password : nil
        Task.detached(priority: .userInitiated) {
            do {
                let url = try PDFExporter.writePDF(report, password: secret)
                await MainActor.run {
                    pdfURL = url
                    working = false
                    switch after {
                    case .share: showShare = true
                    case .preview: preview = IdentifiedURL(url: url)
                    }
                    // Retires the "get a copy out of the house" tip on the home page.
                    UserDefaults.standard.set(true, forKey: "rp.exportedOnce")
                    home.lastExportedAt = Date()
                    Haptics.success()
                }
            } catch {
                await MainActor.run {
                    errorText = error.localizedDescription
                    working = false
                }
            }
        }
    }

    private func makeCSV() {
        let report = ReportData(home: home, includePhotos: false)
        do {
            csvURL = try PDFExporter.writeCSV(report)
            home.lastExportedAt = Date()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

/// The system share sheet (Mail, Messages, Save to Files, print, AirDrop…).
struct ActivitySheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
