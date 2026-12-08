import Foundation

/// Formatadores e utilidades de data/valor em pt-BR.
enum Fmt {
    static let locale = Locale(identifier: "pt_BR")

    private static let currency: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = locale
        f.currencySymbol = "R$"
        return f
    }()

    static func brl(_ value: Double) -> String {
        currency.string(from: NSNumber(value: value)) ?? String(format: "R$ %.2f", value)
    }

    private static func formatter(_ format: String, posix: Bool = false) -> DateFormatter {
        let f = DateFormatter()
        f.locale = posix ? Locale(identifier: "en_US_POSIX") : locale
        f.timeZone = .current
        f.dateFormat = format
        return f
    }

    static let monthTitleFormatter = formatter("MMMM 'de' yyyy")
    static let dayTitleFormatter = formatter("EEEE, d 'de' MMMM")
    static let shortDateFormatter = formatter("dd/MM/yyyy")
    static let dayMonthFormatter = formatter("d 'de' MMM")
    static let isoDayFormatter = formatter("yyyy-MM-dd", posix: true)
    static let monthKeyFormatter = formatter("yyyy-MM", posix: true)

    static func monthTitle(_ date: Date) -> String {
        firstUppercased(monthTitleFormatter.string(from: date))
    }

    /// "dezembro de 2026" → "Dezembro de 2026" (sem deixar o "De" maiúsculo)
    static func firstUppercased(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased(with: locale) + text.dropFirst()
    }

    static func dayTitle(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Hoje" }
        if cal.isDateInYesterday(date) { return "Ontem" }
        return firstUppercased(dayTitleFormatter.string(from: date))
    }

    static let monthShortFormatter = formatter("MMM'/'yyyy")
    static func monthShort(_ date: Date) -> String { monthShortFormatter.string(from: date).replacingOccurrences(of: ".", with: "") }
    static func shortDate(_ date: Date) -> String { shortDateFormatter.string(from: date) }
    static func dayMonth(_ date: Date) -> String { dayMonthFormatter.string(from: date) }

    /// Aceita "1.234,56", "1234.56", "R$ 45" etc.
    static func parseAmount(_ text: String) -> Double? {
        var s = text.replacingOccurrences(of: "R$", with: "")
        s = s.replacingOccurrences(of: " ", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        if s.contains(",") {
            s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        }
        return Double(s)
    }

    static func amountText(_ value: Double) -> String {
        String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",")
    }
}

extension Date {
    var startOfMonth: Date { Calendar.current.dateInterval(of: .month, for: self)?.start ?? self }
    var endOfMonth: Date { Calendar.current.dateInterval(of: .month, for: self)?.end ?? self }
    func addingMonths(_ n: Int) -> Date { Calendar.current.date(byAdding: .month, value: n, to: self) ?? self }
    func addingDays(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: self) ?? self }
    var monthKey: String { Fmt.monthKeyFormatter.string(from: self) }
    var isoDay: String { Fmt.isoDayFormatter.string(from: self) }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    /// minúsculas e sem acentos
    var folded: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Fmt.locale).lowercased()
    }

    /// minúsculas, sem acentos, pontuação vira espaço
    var normalizedForMatching: String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "&."))
        let chars: [Character] = folded.unicodeScalars.map { allowed.contains($0) ? Character($0) : " " }
        return String(chars).split(separator: " ").joined(separator: " ")
    }

    /// Chave para agrupar o mesmo estabelecimento (ex.: "NETFLIX.COM 12/03" → "netflix.com")
    var merchantKey: String {
        let stop: Set<String> = ["pix", "compra", "pag", "pagamento", "debito", "credito", "parcela",
                                 "de", "do", "da", "no", "na", "cartao", "enviado", "recebido", "em"]
        let noDigits = String(normalizedForMatching.filter { !$0.isNumber })
        let words = noDigits.split(separator: " ")
            .map(String.init)
            .filter { $0.count > 1 && !stop.contains($0) }
        return words.prefix(3).joined(separator: " ")
    }
}
