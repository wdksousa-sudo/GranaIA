import SwiftUI

enum SpendCategory: String, CaseIterable, Identifiable, Codable {
    case alimentacao, mercado, transporte, moradia, contas, saude, educacao, lazer, compras,
         assinaturas, viagem, pets, cuidadosPessoais, impostos, tarifas,
         transferencias, investimentos, salario, outrasReceitas, outros

    var id: String { rawValue }

    var name: String {
        switch self {
        case .alimentacao: return "Alimentação"
        case .mercado: return "Mercado"
        case .transporte: return "Transporte"
        case .moradia: return "Moradia"
        case .contas: return "Contas da casa"
        case .saude: return "Saúde"
        case .educacao: return "Educação"
        case .lazer: return "Lazer"
        case .compras: return "Compras"
        case .assinaturas: return "Assinaturas"
        case .viagem: return "Viagem"
        case .pets: return "Pets"
        case .cuidadosPessoais: return "Cuidados pessoais"
        case .impostos: return "Impostos"
        case .tarifas: return "Tarifas e juros"
        case .transferencias: return "Transferências"
        case .investimentos: return "Investimentos"
        case .salario: return "Salário"
        case .outrasReceitas: return "Outras receitas"
        case .outros: return "Outros"
        }
    }

    var icon: String {
        switch self {
        case .alimentacao: return "fork.knife"
        case .mercado: return "cart.fill"
        case .transporte: return "car.fill"
        case .moradia: return "house.fill"
        case .contas: return "bolt.fill"
        case .saude: return "cross.case.fill"
        case .educacao: return "book.fill"
        case .lazer: return "gamecontroller.fill"
        case .compras: return "bag.fill"
        case .assinaturas: return "repeat"
        case .viagem: return "airplane"
        case .pets: return "pawprint.fill"
        case .cuidadosPessoais: return "sparkles"
        case .impostos: return "building.columns.fill"
        case .tarifas: return "percent"
        case .transferencias: return "arrow.left.arrow.right"
        case .investimentos: return "chart.line.uptrend.xyaxis"
        case .salario: return "banknote.fill"
        case .outrasReceitas: return "plus.circle.fill"
        case .outros: return "ellipsis"
        }
    }

    var color: Color {
        switch self {
        case .alimentacao: return .orange
        case .mercado: return .green
        case .transporte: return .blue
        case .moradia: return .brown
        case .contas: return .yellow
        case .saude: return .red
        case .educacao: return .indigo
        case .lazer: return .purple
        case .compras: return .pink
        case .assinaturas: return .teal
        case .viagem: return .cyan
        case .pets: return Color(red: 0.75, green: 0.55, blue: 0.3)
        case .cuidadosPessoais: return Color(red: 0.9, green: 0.45, blue: 0.7)
        case .impostos: return Color(red: 0.45, green: 0.45, blue: 0.55)
        case .tarifas: return Color(red: 0.8, green: 0.25, blue: 0.25)
        case .transferencias: return .gray
        case .investimentos: return .mint
        case .salario: return Color(red: 0.1, green: 0.65, blue: 0.35)
        case .outrasReceitas: return Color(red: 0.2, green: 0.7, blue: 0.55)
        case .outros: return Color(.systemGray2)
        }
    }

    var isIncome: Bool { self == .salario || self == .outrasReceitas }
    /// Transferências e investimentos não entram como gasto
    var countsAsSpending: Bool { !isIncome && self != .transferencias && self != .investimentos }
    var countsAsIncome: Bool { self != .transferencias && self != .investimentos }

    static var expenseCases: [SpendCategory] { allCases.filter { $0.countsAsSpending } }

    /// Aceita o id ("alimentacao") ou o nome ("Alimentação")
    static func from(_ text: String) -> SpendCategory? {
        if let c = SpendCategory(rawValue: text) { return c }
        let f = text.folded.trimmed
        return allCases.first { $0.name.folded == f || $0.rawValue.folded == f }
    }
}
