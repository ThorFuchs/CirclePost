import PlaygroundKit
import SwiftUI

/// The running scenario: what the last step did, and the way on.
struct ScenarioBar: View {
    let desk: Desk
    let run: ScenarioRun
    @Environment(\.language) private var language

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // In a narrow window the button does not name the next scenario,
            // and below a long title the buttons get a line of their own.
            ViewThatFits(in: .horizontal) {
                header(namesNext: true)
                header(namesNext: false)
                VStack(alignment: .leading, spacing: 8) {
                    title
                    controls(namesNext: false).frame(maxWidth: .infinity, alignment: .trailing)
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

    private func header(namesNext: Bool) -> some View {
        HStack {
            title
            Spacer()
            controls(namesNext: namesNext)
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(run.scenario.title.text(language)).font(.headline)
            Text(language("Step \(run.done) of \(run.count)", de: "Schritt \(run.done) von \(run.count)"))
                .font(.callout).foregroundStyle(Color.muted).monospacedDigit()
        }
        .fixedSize()
    }

    private func controls(namesNext: Bool) -> some View {
        HStack {
            if run.isBusy { ProgressView().controlSize(.small) }
            buttons(namesNext: namesNext)
        }
        .fixedSize()
    }

    @ViewBuilder private func buttons(namesNext: Bool) -> some View {
        if !run.isFinished {
            Button(language("End", de: "Beenden")) { desk.endScenario() }.disabled(run.isBusy)
            Button(run.problem == nil ? language("Next Step", de: "Nächster Schritt") : language("Try Again", de: "Erneut versuchen")) {
                desk.nextStep()
            }
            .buttonStyle(.borderedProminent)
            .disabled(run.isBusy)
        } else if let next = run.scenario.next {
            let title = next.title.text(language)
            Button(language("Done", de: "Fertig")) { desk.endScenario() }
            Button(namesNext ? language("Next: \(title)", de: "Weiter: \(title)") : language("Next Scenario", de: "Nächstes Szenario")) {
                desk.begin(next)
            }
            .buttonStyle(.borderedProminent)
            .help(title)
        } else {
            Button(language("Done", de: "Fertig")) { desk.endScenario() }.buttonStyle(.borderedProminent)
        }
    }
}
