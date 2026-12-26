import Foundation
import MsgIQCore

// Usage: msgiq-bench [count ...]   Prints accuracy and speed of the engine on synthetic data.
let sizes = CommandLine.arguments.dropFirst().compactMap { Int($0) }
for size in (sizes.isEmpty ? [1_000, 10_000] : Array(sizes)) {
    let start = Date()
    let data = SyntheticDataset.generate(count: size)
    let generated = Date().timeIntervalSince(start)
    let report = AccuracyReport.run(on: data)
    print("BENCH|\(size)|generate \(String(format: "%.2f", generated)) s")
    for line in report.lines { print("BENCH|\(size)|\(line)") }
    if CommandLine.arguments.contains("--misses") || ProcessInfo.processInfo.environment["MISSES"] != nil {
        let analyzer = MessageAnalyzer()
        var shown = 0
        for item in data {
            let a = analyzer.analyze(item.message)
            let wrong = a.category != item.category || (item.otp != nil && a.otp?.code != item.otp) || (item.amount != nil && a.transaction?.amount != item.amount)
                || (item.reminder != nil && a.reminder?.kind != item.reminder) || (item.isScam != a.isSuspicious)
            if wrong, shown < 40 {
                shown += 1
                print("MISS|want \(item.category.rawValue) scam=\(item.isScam) rem=\(String(describing: item.reminder))|got \(a.category.rawValue) \(a.confidence) otp=\(a.otp?.code ?? "-") amt=\(a.transaction?.amount ?? -1) rem=\(String(describing: a.reminder?.kind)) fraud=\(a.fraud.score)|\(item.message.sender)|\(item.message.body.prefix(150))")
            }
        }
    }
}
