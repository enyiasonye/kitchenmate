// PROTOTYPE — throwaway. Fold probe copied from #18.
import SwiftUI
// MARK: - Fold probe: what survives fold/unfold?

struct FoldProbe: View {
    @State private var stateCounter = 0
    @SceneStorage("probe.counter") private var sceneCounter = 0
    @Environment(\.horizontalSizeClass) private var h
    @Environment(\.verticalSizeClass) private var v
    @State private var path: [Int] = []
    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { g in
                List {
                    Section("Now") {
                        LabeledContent("Size", value: "\(Int(g.size.width))×\(Int(g.size.height)) pt")
                        LabeledContent("Size classes", value: "h: \(h == .regular ? "regular" : "compact")  v: \(v == .regular ? "regular" : "compact")")
                    }
                    Section("Bump, then fold/unfold") {
                        Stepper("@State: \(stateCounter)", value: $stateCounter)
                        Stepper("@SceneStorage: \(sceneCounter)", value: $sceneCounter)
                        NavigationLink("Push level \(path.count + 1)", value: path.count + 1)
                    }
                    Section("Scroll down, fold, see if position holds") {
                        ForEach(0..<60) { Text("Row \($0)") }
                    }
                }
            }
            .navigationTitle("Fold probe")
            .navigationDestination(for: Int.self) { n in
                List { Text("Pushed level \(n)"); NavigationLink("Push level \(n + 1)", value: n + 1) }.navigationTitle("Level \(n)")
            }
        }
    }
}
