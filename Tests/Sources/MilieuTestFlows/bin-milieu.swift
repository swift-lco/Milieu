import TestFlows

@main
enum MilieuTestFlowMain {
    static func main() async {
        await TestFlowCLI.run(
            suite: MilieuFlowSuite.self,
            arguments: CommandLine.arguments
        )
    }
}

enum MilieuFlowSuite: TestFlowRegistry {
    static let title = "Milieu Test Flows"

    static let flows: [TestFlow] = [
        environmentLayerFlow,
    ]
}
