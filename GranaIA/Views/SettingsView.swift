import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var sync: SyncService
    @EnvironmentObject private var lock: AppLock
    @Query(sort: \BankAccount.name) private var accounts: [BankAccount]
    @Query private var transactions: [FinanceTransaction]

    @AppStorage(PrefKey.userName) private var userName = ""
    @AppStorage(PrefKey.claudeModel) private var model = PrefKey.defaultModel
    @AppStorage(PrefKey.lockEnabled) private var lockEnabled = false
    @AppStorage(PrefKey.notificationsEnabled) private var notificationsEnabled = false
    @AppStorage(PrefKey.weeklySummary) private var weeklySummary = false

    @State private var anthropicKey = ""
    @State private var pluggyId = ""
    @State private var pluggySecret = ""
    @State private var itemIds: [String] = []
    @State private var newItemId = ""
    @State private var showImporter = false
    @State private var shareFile: ShareFile?
    @State private var message: String?
    @State private var confirmDeleteAll = false
    @State private var loaded = false
    @State private var showRules = UserDefaults.standard.bool(forKey: "uiRules")

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Seu nome", text: $userName)
                        .textContentType(.givenName)
                } header: {
                    Text("Perfil")
                }

                aiSection
                openFinanceSection

                Section {
                    NavigationLink {
                        RulesView()
                    } label: {
                        Label("Regras automáticas", systemImage: "wand.and.stars")
                    }
                } footer: {
                    Text("Renomeie e categorize sozinho o que chega dos bancos.")
                }

                if !accounts.isEmpty {
                    Section("Contas") {
                        ForEach(accounts) { account in
                            HStack {
                                Image(systemName: account.isCreditCard ? "creditcard.fill" : "building.columns.fill")
                                    .foregroundStyle(.secondary)
                                VStack(alignment: .leading) {
                                    Text(account.displayName).lineLimit(1)
                                    Text(account.source == "demo" ? "Exemplo" : (account.source == "pluggy" ? "Open Finance" : "Manual"))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(Fmt.brl(account.balance)).monospacedDigit()
                            }
                        }
                        .onDelete { offsets in
                            for i in offsets { context.delete(accounts[i]) }
                            try? context.save()
                        }
                    }
                }

                Section {
                    Toggle("Bloquear com \(lock.biometryName)", isOn: $lockEnabled)
                    Toggle("Alertas de orçamento", isOn: $notificationsEnabled)
                        .onChange(of: notificationsEnabled) { _, on in
                            guard on else { return }
                            Task {
                                let granted = await NotificationService.requestAuthorization()
                                if !granted {
                                    notificationsEnabled = false
                                    message = "Permita notificações para o Grana IA nos Ajustes do iPhone."
                                } else {
                                    NotificationService.checkBudgets(context: context)
                                    await Planning.rescheduleBillReminders(context: context)
                                }
                            }
                        }
                    Toggle("Lembrete semanal (domingo, 19h)", isOn: $weeklySummary)
                        .onChange(of: weeklySummary) { _, on in
                            Task {
                                if on { _ = await NotificationService.requestAuthorization() }
                                NotificationService.scheduleWeeklySummary(on)
                            }
                        }
                } header: {
                    Text("Segurança e alertas")
                }

                dataSection

                Section {
                    LabeledContent("Versão", value: "1.0")
                    Text("Grana IA guarda tudo só no seu iPhone. Os dados saem do aparelho apenas para o Pluggy (Open Finance) e, quando você conversa, para a API do Claude.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Sobre")
                }
            }
            .navigationTitle("Ajustes")
            .navigationDestination(isPresented: $showRules) { RulesView() }
            .onAppear(perform: loadSecrets)
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [UTType(filenameExtension: "ofx") ?? .data, .data, .plainText],
                          allowsMultipleSelection: true) { result in
                importFiles(result)
            }
            .sheet(item: $shareFile) { file in ActivityView(items: [file.url]) }
            .alert("Grana IA", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(message ?? "")
            }
            .confirmationDialog("Apagar todos os dados?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
                Button("Apagar tudo", role: .destructive, action: deleteAll)
            } message: {
                Text("Transações, contas, orçamentos e conversas deste iPhone serão apagados. Não dá para desfazer.")
            }
        }
    }

    // MARK: Seções

    private var aiSection: some View {
        Section {
            SecureField("Chave da API (sk-ant-…)", text: $anthropicKey)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: anthropicKey) { _, value in
                    if loaded { KeychainStore.set(value.trimmed, for: SecretKey.anthropic) }
                }
            TextField("Modelo", text: $model)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.callout.monospaced())
            Link(destination: URL(string: "https://console.anthropic.com/settings/keys")!) {
                Label("Criar chave no Console da Anthropic", systemImage: "arrow.up.right.square")
            }
        } header: {
            Text("Inteligência artificial (Claude)")
        } footer: {
            Text("A chave fica guardada no Keychain do iPhone. O uso da API é cobrado pela Anthropic conforme o consumo.")
        }
    }

    private var openFinanceSection: some View {
        Section {
            SecureField("Client ID", text: $pluggyId)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: pluggyId) { _, value in
                    if loaded { KeychainStore.set(value.trimmed, for: SecretKey.pluggyClientId) }
                }
            SecureField("Client Secret", text: $pluggySecret)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: pluggySecret) { _, value in
                    if loaded { KeychainStore.set(value.trimmed, for: SecretKey.pluggyClientSecret) }
                }
            ForEach(itemIds, id: \.self) { id in
                Label(id, systemImage: "link")
                    .font(.caption.monospaced())
                    .lineLimit(1)
            }
            .onDelete { offsets in
                itemIds.remove(atOffsets: offsets)
                SyncService.itemIds = itemIds
            }
            HStack {
                TextField("Item ID da conexão", text: $newItemId)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.callout.monospaced())
                Button("Adicionar") {
                    let id = newItemId.trimmed
                    guard !id.isEmpty, !itemIds.contains(id) else { return }
                    itemIds.append(id)
                    SyncService.itemIds = itemIds
                    newItemId = ""
                }
                .disabled(newItemId.trimmed.isEmpty)
            }
            Button {
                Task { await sync.sync(context: context) }
            } label: {
                HStack {
                    Label("Sincronizar agora", systemImage: "arrow.triangle.2.circlepath")
                    Spacer()
                    if sync.isSyncing { ProgressView() }
                }
            }
            .disabled(sync.isSyncing)
            if let status = sync.lastMessage {
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
            Link(destination: URL(string: "https://meu.pluggy.ai")!) {
                Label("Conectar bancos no Meu Pluggy", systemImage: "building.columns")
            }
            Link(destination: URL(string: "https://dashboard.pluggy.ai")!) {
                Label("Pegar Client ID/Secret no Pluggy", systemImage: "key")
            }
        } header: {
            Text("Open Finance (Meu Pluggy)")
        } footer: {
            Text("1) Conecte seus bancos no Meu Pluggy (grátis). 2) Crie uma aplicação no dashboard do Pluggy e copie Client ID e Secret. 3) Conecte o Meu Pluggy na aplicação e cole aqui o Item ID de cada conexão. O app sincroniza sozinho a cada 6 horas.")
        }
    }

    private var dataSection: some View {
        Section {
            Button {
                showImporter = true
            } label: {
                Label("Importar extrato OFX", systemImage: "square.and.arrow.down")
            }
            Button {
                do {
                    shareFile = ShareFile(url: try DataTransfer.exportCSV(transactions))
                } catch {
                    message = error.localizedDescription
                }
            } label: {
                Label("Exportar transações (CSV)", systemImage: "square.and.arrow.up")
            }
            .disabled(transactions.isEmpty)
            if SampleData.hasDemoData(context) {
                Button {
                    SampleData.remove(from: context)
                } label: {
                    Label("Remover dados de exemplo", systemImage: "wand.and.rays.inverse")
                }
            } else {
                Button {
                    SampleData.load(into: context)
                } label: {
                    Label("Carregar dados de exemplo", systemImage: "wand.and.stars")
                }
            }
            Button(role: .destructive) {
                confirmDeleteAll = true
            } label: {
                Label("Apagar todos os dados", systemImage: "trash")
            }
        } header: {
            Text("Dados")
        } footer: {
            Text("Sem Open Finance? Baixe o extrato em OFX no app ou site do seu banco e importe aqui.")
        }
    }

    // MARK: Ações

    private func loadSecrets() {
        guard !loaded else { return }
        anthropicKey = KeychainStore.get(SecretKey.anthropic)
        pluggyId = KeychainStore.get(SecretKey.pluggyClientId)
        pluggySecret = KeychainStore.get(SecretKey.pluggyClientSecret)
        itemIds = SyncService.itemIds
        DispatchQueue.main.async { loaded = true }
    }

    private func importFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            var total = 0
            do {
                for url in urls { total += try DataTransfer.importOFX(from: url, context: context) }
                message = total == 0 ? "Nenhuma transação nova (talvez já tenham sido importadas)." : "\(total) transação(ões) importada(s)."
            } catch {
                message = error.localizedDescription
            }
        case .failure(let error):
            message = error.localizedDescription
        }
    }

    private func deleteAll() {
        try? context.delete(model: FinanceTransaction.self)
        try? context.delete(model: BankAccount.self)
        try? context.delete(model: Budget.self)
        try? context.delete(model: ChatEntry.self)
        try? context.delete(model: ScheduledBill.self)
        try? context.delete(model: SavingsGoal.self)
        try? context.delete(model: TransactionRule.self)
        try? context.save()
        UserDefaults.standard.removeObject(forKey: PrefKey.lastSync)
    }
}
