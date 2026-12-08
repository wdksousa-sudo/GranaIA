import Foundation
import SwiftData

/// Exportação CSV e importação de extratos OFX (formato que quase todo banco brasileiro oferece).
enum DataTransfer {
    // MARK: CSV

    static func exportCSV(_ txs: [FinanceTransaction]) throws -> URL {
        var lines = ["data;descricao;valor;categoria;conta;observacoes;ignorada"]
        for t in txs.sorted(by: { $0.date > $1.date }) {
            lines.append([
                t.date.isoDay,
                quote(t.title),
                Fmt.amountText(t.amount),
                quote(t.category.name),
                quote(t.accountName),
                quote(t.notes),
                t.isIgnored ? "sim" : "nao",
            ].joined(separator: ";"))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("grana-ia-transacoes.csv")
        // BOM para o Excel abrir acentos corretamente
        try ("\u{FEFF}" + lines.joined(separator: "\n")).write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func quote(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: OFX

    struct ParsedTransaction {
        let id: String
        let date: Date
        let title: String
        let amount: Double
    }

    static func parseOFX(_ text: String) -> (bank: String?, transactions: [ParsedTransaction]) {
        var result: [ParsedTransaction] = []
        let posix = DateFormatter()
        posix.locale = Locale(identifier: "en_US_POSIX")
        posix.timeZone = .current
        posix.dateFormat = "yyyyMMdd"

        let bank = tag("ORG", in: text)
        for block in text.components(separatedBy: "<STMTTRN>").dropFirst() {
            let body = block.components(separatedBy: "</STMTTRN>").first ?? block
            guard let amountText = tag("TRNAMT", in: body),
                  let amount = Double(amountText.replacingOccurrences(of: ",", with: ".")),
                  let dateText = tag("DTPOSTED", in: body),
                  let date = posix.date(from: String(dateText.prefix(8))) else { continue }
            let title = tag("MEMO", in: body) ?? tag("NAME", in: body) ?? "Transação"
            let fitid = tag("FITID", in: body) ?? "\(dateText.prefix(8))-\(amountText)-\(title)"
            result.append(ParsedTransaction(id: "ofx-\(fitid)-\(dateText.prefix(8))-\(amountText)",
                                            date: date.addingTimeInterval(12 * 3600),
                                            title: title, amount: amount))
        }
        return (bank, result)
    }

    private static func tag(_ name: String, in body: String) -> String? {
        guard let range = body.range(of: "<\(name)>", options: .caseInsensitive) else { return nil }
        let rest = body[range.upperBound...]
        let end = rest.firstIndex(where: { $0 == "<" || $0 == "\n" || $0 == "\r" }) ?? rest.endIndex
        let value = rest[..<end].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    /// Importa um arquivo OFX. Retorna quantas transações novas entraram.
    @MainActor
    static func importOFX(from url: URL, context: ModelContext) throws -> Int {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252)
                ?? String(data: data, encoding: .isoLatin1) else {
            throw ClaudeError(message: "Não consegui ler o arquivo.")
        }
        let parsed = parseOFX(text)
        guard !parsed.transactions.isEmpty else {
            throw ClaudeError(message: "Nenhuma transação encontrada. O arquivo é um extrato OFX?")
        }

        let existing = Set(try context.fetch(FetchDescriptor<FinanceTransaction>()).map(\.id))
        let accountName = "\(parsed.bank ?? "Extrato") · OFX"
        let rules = RuleEngine.activeRules(context)
        var added = 0
        for p in parsed.transactions where !existing.contains(p.id) {
            let category = Categorizer.categorize(description: p.title, amount: p.amount, providerCategory: nil)
            let tx = FinanceTransaction(id: p.id, date: p.date, title: p.title, amount: p.amount,
                                        category: category, accountName: accountName, source: "ofx")
            context.insert(tx)
            RuleEngine.apply(rules, to: tx)
            added += 1
        }
        try context.save()
        NotificationService.checkBudgets(context: context)
        return added
    }
}
