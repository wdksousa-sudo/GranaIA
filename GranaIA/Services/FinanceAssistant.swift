import Foundation
import SwiftData

/// O "agente" financeiro: conversa com o Claude e deixa ele usar as FinanceTools num loop.
@MainActor
final class FinanceAssistant: ObservableObject {
    @Published var isThinking = false
    @Published var status = ""

    private let maxSteps = 8
    private let historyLimit = 20

    func send(_ text: String, context: ModelContext) async {
        let question = text.trimmed
        guard !question.isEmpty, !isThinking else { return }

        context.insert(ChatEntry(role: "user", text: question))
        try? context.save()

        let apiKey = KeychainStore.get(SecretKey.anthropic)
        guard !apiKey.isEmpty else {
            reply("Para eu conversar com você, adicione sua chave da API da Anthropic em **Ajustes → Inteligência artificial**. É rapidinho!", role: "error", context: context)
            return
        }

        isThinking = true
        status = "Pensando…"
        defer { isThinking = false; status = "" }

        let model = UserDefaults.standard.string(forKey: PrefKey.claudeModel).flatMap { $0.trimmed.isEmpty ? nil : $0.trimmed }
            ?? PrefKey.defaultModel
        let client = ClaudeClient(apiKey: apiKey, model: model)
        let tools = FinanceTools(context: context)
        var messages = buildHistory(context: context)
        let system = systemPrompt(context: context)

        do {
            for _ in 0..<maxSteps {
                let response = try await client.createMessage(system: system, messages: messages,
                                                              tools: FinanceTools.definitions)
                let content = response["content"] as? [[String: Any]] ?? []
                messages.append(["role": "assistant", "content": content])

                let toolUses = content.filter { ($0["type"] as? String) == "tool_use" }
                let stopReason = response["stop_reason"] as? String
                if toolUses.isEmpty || stopReason != "tool_use" {
                    let answer = content
                        .compactMap { ($0["type"] as? String) == "text" ? $0["text"] as? String : nil }
                        .joined(separator: "\n")
                        .trimmed
                    reply(answer.isEmpty ? "Não consegui formular uma resposta. Pode reformular?" : answer,
                          role: "assistant", context: context)
                    return
                }

                var results: [[String: Any]] = []
                for use in toolUses {
                    let name = use["name"] as? String ?? ""
                    let id = use["id"] as? String ?? ""
                    let input = use["input"] as? [String: Any] ?? [:]
                    status = FinanceTools.statusLabel(name)
                    results.append(["type": "tool_result", "tool_use_id": id, "content": tools.run(name: name, input: input)])
                }
                messages.append(["role": "user", "content": results])
                status = "Pensando…"
            }
            reply("Essa ficou complexa demais para mim de uma vez. Pode dividir em perguntas menores?", role: "error", context: context)
        } catch {
            reply("⚠️ \(error.localizedDescription)", role: "error", context: context)
        }
    }

    func clearHistory(context: ModelContext) {
        try? context.delete(model: ChatEntry.self)
        try? context.save()
    }

    // MARK: - Privado

    private func reply(_ text: String, role: String, context: ModelContext) {
        context.insert(ChatEntry(role: role, text: text))
        try? context.save()
    }

    /// Histórico de texto (sem blocos de ferramenta), alternando user/assistant e começando com user.
    private func buildHistory(context: ModelContext) -> [[String: Any]] {
        let entries = (try? context.fetch(FetchDescriptor<ChatEntry>(sortBy: [SortDescriptor(\.date)]))) ?? []
        var messages: [[String: Any]] = []
        for entry in entries.suffix(historyLimit) where entry.role == "user" || entry.role == "assistant" {
            if let last = messages.last, (last["role"] as? String) == entry.role, let previous = last["content"] as? String {
                messages[messages.count - 1]["content"] = previous + "\n\n" + entry.text
            } else {
                messages.append(["role": entry.role, "content": entry.text])
            }
        }
        while let first = messages.first, (first["role"] as? String) != "user" { messages.removeFirst() }
        return messages
    }

    private func systemPrompt(context: ModelContext) -> String {
        let txs = (try? context.fetch(FetchDescriptor<FinanceTransaction>(sortBy: [SortDescriptor(\.date)]))) ?? []
        let accounts = (try? context.fetch(FetchDescriptor<BankAccount>())) ?? []
        let name = UserDefaults.standard.string(forKey: PrefKey.userName) ?? ""
        let today = Fmt.dayTitleFormatter.string(from: .now)
        let categories = SpendCategory.allCases.map { "\($0.rawValue) (\($0.name))" }.joined(separator: ", ")
        let range = txs.isEmpty ? "nenhuma transação ainda"
            : "\(txs.count) transações de \(Fmt.shortDate(txs.first!.date)) a \(Fmt.shortDate(txs.last!.date))"
        let accountList = accounts.isEmpty ? "nenhuma conta conectada" : accounts.map(\.displayName).joined(separator: "; ")

        return """
        Você é o Grana, um assistente financeiro pessoal brasileiro: simpático, direto e prático.
        Hoje é \(today) (\(Date().isoDay)).\(name.isEmpty ? "" : " O usuário se chama \(name).")

        Você acessa as finanças reais do usuário pelas ferramentas. SEMPRE use as ferramentas para obter números — nunca invente valores, datas ou estabelecimentos.

        Como responder:
        - Português do Brasil, tom de conversa (como no WhatsApp), curto e claro. Parágrafos curtos ou listas simples com "-". Use **negrito** só para destacar números-chave.
        - Valores no formato R$ 1.234,56.
        - Nas transações, gasto é negativo e receita é positiva. Transferências e investimentos não contam como gasto.
        - Quando o usuário pedir para registrar gasto/receita, criar orçamento ou mudar categoria, use a ferramenta e confirme o que foi feito.
        - Você também gerencia contas fixas (vencimentos), metas de economia e regras automáticas. Ao ver cobranças mensais, ofereça cadastrá-las como conta fixa; ao ver nomes confusos no extrato, ofereça criar uma regra.
        - Seja proativo: aponte assinaturas esquecidas, gastos fora do padrão e dicas concretas de economia, sem julgamentos.
        - Se faltar dado (ex.: nenhuma conta conectada), explique como conectar em Ajustes (Open Finance via Meu Pluggy) ou importar um extrato OFX.
        - Não dê recomendação personalizada de investimento (compre/venda X); pode explicar conceitos gerais e lembrar que não é consultor financeiro.

        Categorias (id e nome): \(categories).
        Dados disponíveis: \(range). Contas: \(accountList).
        """
    }
}
