import SwiftUI

struct ContentView: View {
    /// URL della pagina Jarvis pubblicato. Modificabile dalle impostazioni in-app
    /// (ingranaggio in basso a destra) senza ricompilare.
    @AppStorage("jarvisURL") private var jarvisURLString =
        "https://raw.githack.com/CantaCristian/jarvis-os/933d760c5e5a974b1ac6fc4cb8b0dacf44dd5052/index.html"

    @StateObject private var liveActivity = LiveActivityManager.shared
    @State private var showingSettings = false
    @State private var draftURL = ""

    private var jarvisURL: URL {
        URL(string: jarvisURLString)
            ?? URL(string: "https://raw.githack.com/CantaCristian/jarvis-os/main/index.html")!
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            JarvisWebView(url: jarvisURL) { message in
                handleStateMessage(message)
            }
            .ignoresSafeArea()

            controlBar
        }
        .sheet(isPresented: $showingSettings) {
            settingsSheet
        }
    }

    /// Barra minima sopra la pagina: prova Dynamic Island + impostazioni URL.
    private var controlBar: some View {
        HStack(spacing: 12) {
            Button {
                liveActivity.start(with: .listening())
            } label: {
                Label("Ascolto", systemImage: "mic.fill")
            }

            Button {
                liveActivity.start(with: .timer(minutes: 5))
            } label: {
                Label("Timer 5′", systemImage: "timer")
            }

            Button {
                liveActivity.end()
            } label: {
                Label("Fine", systemImage: "xmark.circle")
            }

            Spacer()

            Button {
                draftURL = jarvisURLString
                showingSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
            }
            .accessibilityLabel("Impostazioni")
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section("Pagina Jarvis") {
                    TextField("URL", text: $draftURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Text("Incolla qui il link pubblicato più recente di Jarvis. "
                         + "La pagina può aggiornare la Dynamic Island con "
                         + "window.JarvisNative.setState({mode:\"listening\"}).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Dynamic Island") {
                    LabeledContent("Live Activities",
                                   value: liveActivity.areActivitiesEnabled ? "Attive" : "Disattivate")
                    LabeledContent("Stato", value: liveActivity.isActive ? "In corso" : "Ferma")
                    if let error = liveActivity.lastError {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Jarvis")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { showingSettings = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva") {
                        let trimmed = draftURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty { jarvisURLString = trimmed }
                        showingSettings = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    /// Messaggi dalla pagina web: { mode, title, detail, minutes }
    private func handleStateMessage(_ message: [String: Any]) {
        let mode = message["mode"] as? String ?? "idle"
        let title = message["title"] as? String
        let detail = message["detail"] as? String ?? ""

        switch mode {
        case "end":
            liveActivity.end()
        case "listening":
            liveActivity.start(with: .listening(detail: detail.isEmpty ? "Di' pure, Cristian" : detail))
        case "thinking":
            liveActivity.update(with: .thinking(detail: detail))
        case "speaking":
            liveActivity.update(with: .speaking(detail: detail))
        case "timer":
            let minutes = (message["minutes"] as? NSNumber)?.intValue ?? 5
            liveActivity.start(with: .timer(minutes: minutes, label: title ?? "Timer"))
        case "action":
            liveActivity.update(with: .action(title ?? "Azione in corso", detail: detail))
        default:
            liveActivity.update(with: .idle())
        }
    }
}

#Preview {
    ContentView()
}
