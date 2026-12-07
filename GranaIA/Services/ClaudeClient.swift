import Foundation

struct ClaudeError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Cliente mínimo da Messages API da Anthropic, com suporte a ferramentas (tool use).
final class ClaudeClient {
    private let apiKey: String
    private let model: String

    init(apiKey: String, model: String) {
        self.apiKey = apiKey
        self.model = model
    }

    func createMessage(system: String, messages: [[String: Any]], tools: [[String: Any]],
                       maxTokens: Int = 2048) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")

        var body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "system": system,
            "messages": messages,
        ]
        if !tools.isEmpty { body["tools"] = tools }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            let message = (json["error"] as? [String: Any])?["message"] as? String ?? "HTTP \(http.statusCode)"
            switch http.statusCode {
            case 401: throw ClaudeError(message: "Chave da API inválida. Confira em Ajustes.")
            case 429: throw ClaudeError(message: "Muitas requisições agora. Tente de novo em instantes.")
            case 529: throw ClaudeError(message: "A API está sobrecarregada. Tente de novo em instantes.")
            default: throw ClaudeError(message: "Erro da API (\(http.statusCode)): \(message)")
            }
        }
        return json
    }
}
