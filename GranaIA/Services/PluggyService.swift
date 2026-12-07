import Foundation

/// Cliente da API do Pluggy (agregador de Open Finance Brasil).
/// Para uso pessoal e gratuito: conecte seus bancos em https://meu.pluggy.ai e use
/// o client ID/secret do https://dashboard.pluggy.ai (veja o README).
struct PluggyError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct PluggyItem: Decodable {
    struct Connector: Decodable { let name: String }
    let id: String
    let status: String?
    let connector: Connector?
}

struct PluggyAccount: Decodable {
    let id: String
    let name: String
    let marketingName: String?
    let type: String
    let subtype: String?
    let balance: Double?
    let number: String?
}

struct PluggyTransaction: Decodable {
    let id: String
    let description: String
    let amount: Double
    let date: String
    let category: String?
    let type: String?
}

private struct PluggyPage<T: Decodable>: Decodable {
    let results: [T]
    let totalPages: Int?
    let page: Int?
}

private struct PluggyAuth: Decodable { let apiKey: String }

final class PluggyService {
    private let baseURL = "https://api.pluggy.ai"
    private let clientId: String
    private let clientSecret: String
    private var apiKey: String?

    init(clientId: String, clientSecret: String) {
        self.clientId = clientId
        self.clientSecret = clientSecret
    }

    private func authenticate() async throws -> String {
        if let apiKey { return apiKey }
        var request = URLRequest(url: URL(string: "\(baseURL)/auth")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["clientId": clientId, "clientSecret": clientSecret])
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response, data, context: "autenticação")
        let key = try JSONDecoder().decode(PluggyAuth.self, from: data).apiKey
        apiKey = key
        return key
    }

    private func get<T: Decodable>(_ path: String, query: [URLQueryItem] = []) async throws -> T {
        let key = try await authenticate()
        var components = URLComponents(string: baseURL + path)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!)
        request.setValue(key, forHTTPHeaderField: "X-API-KEY")
        request.timeoutInterval = 60
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response, data, context: path)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw PluggyError(message: "Resposta inesperada do Pluggy em \(path): \(error.localizedDescription)")
        }
    }

    private func check(_ response: URLResponse, _ data: Data, context: String) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let message = body?["message"] as? String ?? "HTTP \(http.statusCode)"
            if http.statusCode == 401 || http.statusCode == 403 {
                throw PluggyError(message: "Pluggy recusou as credenciais (\(message)). Confira o Client ID e o Secret.")
            }
            throw PluggyError(message: "Erro do Pluggy (\(context)): \(message)")
        }
    }

    func item(_ id: String) async throws -> PluggyItem {
        try await get("/items/\(id)")
    }

    func accounts(itemId: String) async throws -> [PluggyAccount] {
        let page: PluggyPage<PluggyAccount> = try await get("/accounts", query: [URLQueryItem(name: "itemId", value: itemId)])
        return page.results
    }

    func transactions(accountId: String, from: Date) async throws -> [PluggyTransaction] {
        var all: [PluggyTransaction] = []
        var page = 1
        while true {
            let result: PluggyPage<PluggyTransaction> = try await get("/transactions", query: [
                URLQueryItem(name: "accountId", value: accountId),
                URLQueryItem(name: "from", value: from.isoDay),
                URLQueryItem(name: "pageSize", value: "500"),
                URLQueryItem(name: "page", value: String(page)),
            ])
            all += result.results
            let total = result.totalPages ?? 1
            if page >= total || result.results.isEmpty || page >= 40 { break }
            page += 1
        }
        return all
    }

    static func parseDate(_ text: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: text) { return d }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: text) { return d }
        return Fmt.isoDayFormatter.date(from: String(text.prefix(10)))
    }
}
