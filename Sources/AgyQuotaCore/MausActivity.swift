import Foundation

public enum MausActivity {
    public struct Bot: Decodable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let modelSelection: Model?
        let busy: Bool
        let activity: String?
        let hidden: Bool?
        let tasks: [TaskStatus]?

        private var workingTasks: [TaskStatus] {
            (tasks ?? []).filter { $0.busy == true && $0.activity == "working" }
        }

        var isWorking: Bool {
            (busy && activity == "working") || !workingTasks.isEmpty
        }

        public var workingModels: [Model] {
            let selected = workingTasks.compactMap { $0.modelSelection ?? modelSelection }
            if selected.isEmpty { return modelSelection.map { [$0] } ?? [] }
            var seen = Set<Model>()
            return selected.filter { seen.insert($0).inserted }
        }

        public func models(using instanceIDs: Set<String>) -> [Model] {
            workingModels.filter { model in
                guard let id = model.instanceId else { return false }
                return instanceIDs.contains(id)
            }
        }

        struct TaskStatus: Decodable, Sendable {
            let busy: Bool?
            let activity: String?
            let modelSelection: Model?
        }

        public struct Model: Decodable, Sendable, Hashable {
            public let instanceId: String?
            public let model: String?
        }
    }

    public struct AccountLink: Decodable, Sendable {
        public let name: String
        public let profileID: String?
        public let instanceIDs: Set<String>
    }

    private struct Response: Decodable {
        let bots: [Bot]
    }

    public static func fetch() async -> [Bot]? {
        await fetch(from: URL(string: "http://127.0.0.1:8799/api/bots?messages=0")!)
    }

    public static func tailnetStatusURL(host: String) -> URL? {
        let name = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        let valid = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-")
        guard labels.count >= 4, labels.suffix(2).elementsEqual(["ts", "net"]),
              labels.allSatisfy({ !$0.isEmpty && $0.count <= 63 && !$0.hasPrefix("-") && !$0.hasSuffix("-")
                  && $0.unicodeScalars.allSatisfy { valid.contains($0) } }) else { return nil }
        return URL(string: "https://\(name):8443/agy-bot-status")
    }

    public static func fetch(from url: URL) async -> [Bot]? {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let result = response as? HTTPURLResponse, result.statusCode == 200,
              result.url == url, data.count <= 1_048_576,
              let payload = try? JSONDecoder().decode(Response.self, from: data) else { return nil }

        return payload.bots.filter { $0.hidden != true && $0.isWorking }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
