import Foundation

/// Categorização automática: regras aprendidas do usuário → palavras-chave brasileiras → categoria do Open Finance.
enum Categorizer {
    private static let rulesKey = "learnedCategoryRules"

    // A ordem importa: a primeira regra que bater vence.
    private static let keywordRules: [(SpendCategory, [String])] = [
        (.salario, ["salario", "folha de pagamento", "proventos", "vencimentos", "pro labore", "prolabore"]),
        (.transferencias, ["pagamento de fatura", "pagamento fatura", "pgto fatura", "pag fatura",
                           "transferencia entre contas", "ted mesma titularidade"]),
        (.assinaturas, ["netflix", "spotify", "disney", "hbo", "max.com", "prime video", "amazon prime",
                        "youtube premium", "youtubepremium", "google one", "apple.com bill", "apple.com",
                        "icloud", "deezer", "globoplay", "paramount", "chatgpt", "openai", "anthropic",
                        "claude.ai", "adobe", "microsoft 365", "xbox", "playstation", "crunchyroll",
                        "canva", "dropbox", "tinder", "duolingo", "kindle unlimited", "audible"]),
        (.alimentacao, ["ifood", "uber eats", "rappi", "restaurante", "lanchonete", "padaria", "pizzaria",
                        "burger", "mcdonald", "mc donald", "starbucks", "cafeteria", "churrascaria",
                        "sushi", "habib", "subway", "outback", "ze delivery", "bar do", "boteco",
                        "acai", "sorveteria", "doceria", "pastelaria", "giraffas", "spoleto"]),
        (.transporte, ["uber", "99app", "99 pop", "99pop", "99 taxi", "cabify", "posto", "shell", "ipiranga",
                       "petrobras", "br mania", "combustivel", "estacionamento", "estapar", "sem parar",
                       "conectcar", "veloe", "metro", "bilhete unico", "sptrans", "onibus", "pedagio",
                       "zul digital", "localiza", "movida", "unidas"]),
        (.compras, ["amazon", "mercadolivre", "mercado livre", "mercadopago", "shopee", "magalu",
                    "magazine luiza", "americanas", "shein", "aliexpress", "renner", "riachuelo",
                    "c&a", "zara", "centauro", "netshoes", "casas bahia", "leroy", "kabum", "temu",
                    "decathlon", "fast shop", "ponto frio", "tok&stok", "camicado"]),
        (.mercado, ["supermercado", "supermerc", "mercado", "carrefour", "pao de acucar", "assai", "atacadao",
                    "hortifruti", "sams club", "zaffari", "condor", "savegnago", "st marche",
                    "dia brasil", "oba hortifruti", "guanabara", "mundial", "prezunic", "sonda",
                    "atacarejo", "sacolao", "acougue", "emporio"]),
        (.moradia, ["aluguel", "condominio", "iptu", "quintoandar", "quinto andar", "imobiliaria"]),
        (.contas, ["enel", "light s", "cemig", "copel", "celesc", "coelba", "energisa", "sabesp", "cedae",
                   "copasa", "sanepar", "comgas", "naturgy", " vivo ", " claro ", "tim brasil", "operadora",
                   "internet", "energia eletrica", "conta de luz", "conta de agua", "gas encanado"]),
        (.saude, ["farmacia", "drogasil", "droga raia", "drogaria", "pague menos", "panvel", "drogao",
                  "hospital", "clinica", "laboratorio", "fleury", " dasa ", "unimed", "amil", "hapvida",
                  "bradesco saude", "sulamerica", "odonto", "dentista", "medico", "psicolog",
                  "smart fit", "smartfit", "academia", "gympass", "wellhub", "totalpass", "bluefit"]),
        (.educacao, ["escola", "faculdade", "universidade", "curso", "udemy", "alura", "coursera",
                     "livraria", "colegio", "mensalidade", "rocketseat", "estacio", "anhanguera"]),
        (.lazer, ["cinema", "cinemark", "kinoplex", "ingresso", "sympla", "eventim", "ticketmaster",
                  "teatro", "steam", "nintendo", "parque", "clube", "boliche"]),
        (.viagem, ["hotel", "airbnb", "booking", "latam", "gol linhas", "voegol", "azul linhas",
                   "voeazul", "decolar", "123milhas", "passagem", "hostel", "pousada", "buser",
                   "clickbus", "rodoviaria"]),
        (.pets, ["petz", "cobasi", "petshop", "pet shop", "veterinari", "petlove"]),
        (.cuidadosPessoais, ["salao", "barbearia", "cabeleireir", "boticario", "natura", "sephora",
                             "manicure", "estetica", "depilacao", "perfumaria"]),
        (.impostos, ["darf", "das simples", "ipva", "imposto", "receita federal", "detran",
                     "licenciamento", " gru ", "dpvat"]),
        (.tarifas, ["tarifa", "anuidade", "iof", "juros", "multa", "encargos", "cesta de servicos"]),
        (.investimentos, ["aplicacao", "resgate", "cdb", "tesouro direto", "corretora", "xp investimentos",
                          "btg pactual", "nuinvest", "poupanca", " lci ", " lca ", "rendimento"]),
        (.transferencias, ["transferencia", "pix enviado", "pix recebido", " ted ", " doc "]),
    ]

    static func categorize(description: String, amount: Double, providerCategory: String?) -> SpendCategory {
        let key = description.merchantKey
        if !key.isEmpty, let learned = learnedRules()[key], let cat = SpendCategory(rawValue: learned) {
            return cat
        }

        let text = " " + description.normalizedForMatching + " "
        for (category, words) in keywordRules {
            if words.contains(where: { text.contains($0) }) {
                // Uma "transferência recebida" com nome de pessoa costuma ser receita
                if category.isIncome && amount < 0 { continue }
                return category
            }
        }

        if let provider = providerCategory, let mapped = map(provider: provider) {
            if mapped.isIncome && amount < 0 { return .outros }
            return mapped
        }

        if text.contains(" pix ") { return .transferencias }
        return amount > 0 ? .outrasReceitas : .outros
    }

    /// Mapeia as categorias (em inglês) devolvidas pelo Pluggy/Open Finance.
    static func map(provider: String) -> SpendCategory? {
        let p = provider.folded
        let table: [(String, SpendCategory)] = [
            ("salary", .salario), ("credit card payment", .transferencias), ("transfer", .transferencias),
            ("investment", .investimentos), ("groceries", .mercado), ("supermarket", .mercado),
            ("food delivery", .alimentacao), ("eating out", .alimentacao), ("restaurant", .alimentacao),
            ("food", .alimentacao), ("taxi", .transporte), ("ride", .transporte), ("gas station", .transporte),
            ("parking", .transporte), ("toll", .transporte), ("public transport", .transporte),
            ("transport", .transporte), ("rent", .moradia), ("housing", .moradia), ("electricity", .contas),
            ("water", .contas), ("telecommunication", .contas), ("internet", .contas), ("utilities", .contas),
            ("pharmacy", .saude), ("health", .saude), ("gym", .saude), ("wellness", .saude),
            ("education", .educacao), ("video streaming", .assinaturas), ("music streaming", .assinaturas),
            ("digital services", .assinaturas), ("subscription", .assinaturas), ("leisure", .lazer),
            ("entertainment", .lazer), ("tickets", .lazer), ("gaming", .lazer), ("shopping", .compras),
            ("clothing", .compras), ("electronics", .compras), ("travel", .viagem), ("accomodation", .viagem),
            ("accommodation", .viagem), ("airport", .viagem), ("pet", .pets), ("tax", .impostos),
            ("bank fees", .tarifas), ("interest", .tarifas), ("late payment", .tarifas),
        ]
        return table.first { p.contains($0.0) }?.1
    }

    // MARK: - Regras aprendidas

    static func learnedRules() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: rulesKey) as? [String: String] ?? [:]
    }

    static func forget(key: String) {
        var rules = learnedRules()
        rules.removeValue(forKey: key)
        UserDefaults.standard.set(rules, forKey: rulesKey)
    }

    /// Guarda "esse estabelecimento é dessa categoria" para as próximas sincronizações.
    static func learn(description: String, category: SpendCategory) {
        let key = description.merchantKey
        guard !key.isEmpty else { return }
        var rules = learnedRules()
        rules[key] = category.rawValue
        UserDefaults.standard.set(rules, forKey: rulesKey)
    }
}
