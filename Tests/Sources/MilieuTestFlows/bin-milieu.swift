import TestFlows

@main
enum MilieuTestFlowMain {
    static func main() async {
        await TestFlowCLI.run(MilieuFlowSuite.suite)
    }
}

enum MilieuFlowSuite {
    static let suite = TestSuite("milieu", title: "Milieu Test Flows", tests: [
        environmentLayerFlow,
    ])
}
