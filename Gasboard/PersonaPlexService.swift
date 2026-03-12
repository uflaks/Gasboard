//
//  PersonaPlexService.swift
//  Gasboard
//
//  PersonaPlex-7B local LLM client.
//  Expects an Ollama-compatible server running at baseURL (default: http://localhost:11434).
//  Run: `ollama run personaplex-7b` or configure baseURL to point at your inference server.
//

import Foundation

struct ChatMessage: Codable, Identifiable {
    let id: UUID
    let role: String
    let content: String

    init(id: UUID = UUID(), role: String, content: String) {
        self.id = id
        self.role = role
        self.content = content
    }

    enum CodingKeys: String, CodingKey {
        case role, content
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.role = try container.decode(String.self, forKey: .role)
        self.content = try container.decode(String.self, forKey: .content)
    }
}

enum PersonaPlexError: LocalizedError {
    case serverUnreachable
    case unexpectedResponse

    var errorDescription: String? {
        switch self {
        case .serverUnreachable:
            return "PersonaPlex-7B server is unreachable. Ensure the inference server is running at the configured URL."
        case .unexpectedResponse:
            return "Received an unexpected response from the PersonaPlex-7B server."
        }
    }
}

class PersonaPlexService {
    let baseURL: URL
    let modelName: String

    private let systemPrompt = "You are PersonaPlex-7B, a helpful and concise voice assistant. Keep responses brief and conversational since they will be read aloud."

    init(baseURL: URL = URL(string: "http://localhost:11434")!, modelName: String = "personaplex-7b") {
        self.baseURL = baseURL
        self.modelName = modelName
    }

    func chat(history: [ChatMessage], userMessage: String) async throws -> String {
        let url = baseURL.appendingPathComponent("api/chat")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 60

        var messages: [[String: String]] = [
            ["role": "system", "content": systemPrompt]
        ]
        messages += history.map { ["role": $0.role, "content": $0.content] }
        messages.append(["role": "user", "content": userMessage])

        let body: [String: Any] = [
            "model": modelName,
            "messages": messages,
            "stream": false
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw PersonaPlexError.serverUnreachable
        }

        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let message = json["message"] as? [String: Any],
            let content = message["content"] as? String
        else {
            throw PersonaPlexError.unexpectedResponse
        }

        return content
    }
}
