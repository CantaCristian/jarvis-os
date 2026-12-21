import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// Attributi condivisi tra app e widget extension.
/// IMPORTANTE in Xcode: questo file deve appartenere a ENTRAMBI i target
/// (Jarvis e JarvisWidgetExtension) — vedi README, passo 4.
struct JarvisActivityAttributes: ActivityAttributes {

    /// Stato dinamico aggiornabile della Live Activity / Dynamic Island.
    struct ContentState: Codable, Hashable {
        /// "listening" (ascolto), "thinking" (sta pensando),
        /// "speaking" (sta parlando), "timer", "action" (azione in corso), "idle"
        var mode: String
        /// Titolo breve, es. "Jarvis in ascolto"
        var title: String
        /// Dettaglio breve, es. "Di' pure, Cristian" oppure il nome dell'azione
        var detail: String
        /// Solo per mode == "timer": quando il timer finisce.
        /// La Dynamic Island mostra il conto alla rovescia da sola.
        var timerEndDate: Date?
        /// Quando è iniziato lo stato corrente (per mostrare il tempo trascorso).
        var startedAt: Date

        static func listening(detail: String = "Di' pure, Cristian") -> ContentState {
            ContentState(mode: "listening", title: "Jarvis in ascolto",
                         detail: detail, timerEndDate: nil, startedAt: Date())
        }

        static func thinking(detail: String = "Un attimo…") -> ContentState {
            ContentState(mode: "thinking", title: "Jarvis sta pensando",
                         detail: detail, timerEndDate: nil, startedAt: Date())
        }

        static func speaking(detail: String = "") -> ContentState {
            ContentState(mode: "speaking", title: "Jarvis sta parlando",
                         detail: detail, timerEndDate: nil, startedAt: Date())
        }

        static func timer(minutes: Int, label: String = "Timer") -> ContentState {
            ContentState(mode: "timer", title: label,
                         detail: "\(minutes) minuti",
                         timerEndDate: Date().addingTimeInterval(TimeInterval(minutes * 60)),
                         startedAt: Date())
        }

        static func action(_ name: String, detail: String = "") -> ContentState {
            ContentState(mode: "action", title: name,
                         detail: detail, timerEndDate: nil, startedAt: Date())
        }

        static func idle() -> ContentState {
            ContentState(mode: "idle", title: "Jarvis pronto",
                         detail: "", timerEndDate: nil, startedAt: Date())
        }

        /// Nome dell'icona SF Symbol per la modalità corrente.
        var symbolName: String {
            switch mode {
            case "listening": return "mic.fill"
            case "thinking":  return "brain.head.profile"
            case "speaking":  return "waveform"
            case "timer":     return "timer"
            case "action":    return "bolt.fill"
            default:          return "circle.dotted"
            }
        }
    }

    /// Nome mostrato nella Live Activity (fisso per tutta la durata).
    var assistantName: String = "Jarvis"
}
#endif
