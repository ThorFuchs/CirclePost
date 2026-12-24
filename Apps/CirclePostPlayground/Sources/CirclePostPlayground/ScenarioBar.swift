import PlaygroundKit
import SwiftUI

/// The running scenario: what the last step did, and the way on.
struct ScenarioBar: View {
    let desk: Desk
    let run: ScenarioRun
    @Environment(\.language) private var language

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(run.scenario.title.text(language)).font(.headline).lineLimit(1)
                Text(language("Step \(run.done) of \(run.count)", de: "Schritt \(run.done) von \(run.count)"))
                    .font(.callout).foregroundStyle(Color.muted).monospacedDigit().fixedSize()
                Spacer()
                if run.isBusy { ProgressView().controlSize(.small) }
                if !run.isFinished {
                    Button(language("End", de: "Beenden")) { desk.endScenario() }.disabled(run.isBusy)
                    Button(run.problem == nil ? language("Next Step", de: "Nächster Schritt") : language("Try Again", de: "Erneut versuchen")) {
                        desk.nextStep()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(run.isBusy)
                } else {
                    if let next = run.scenario.next {
                        Button(language("Done", de: "Fertig")) { desk.endScenario() }
                        Button(language("Next: \(next.title.english)", de: "Weiter: \(next.title.german)")) { desk.begin(next) }
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button(language("Done", de: "Fertig")) { desk.endScenario() }.buttonStyle(.borderedProminent)
                    }
                }
            }
            if let sentence = run.sentence {
                Text(sentence.text(language)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            if let problem = run.problem { Problem(text: problem.text(language)) }
            if run.scenario.needsOwnServer {
                Text(language("This scenario has a server of its own, because the clock cannot go back. Your Circles return at the end.",
                              de: "Dieses Szenario hat einen eigenen Server, weil die Uhr nicht zurückgeht. Deine Circles kommen am Ende wieder."))
                    .font(.callout).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentSoft, in: RoundedRectangle(cornerRadius: 12))
        .padding([.horizontal, .top], 14)
        .accessibilityElement(children: .contain)
    }
}
