import SwiftUI
import SwiftData

struct ChatView: View {
    @Query(sort: \ChatEntry.date) private var entries: [ChatEntry]
    @EnvironmentObject private var assistant: FinanceAssistant
    @Environment(\.modelContext) private var context
    @State private var input = ""
    @State private var confirmClear = false
    @FocusState private var focused: Bool

    private let suggestions = [
        "Quanto gastei este mês?",
        "Onde estou gastando mais?",
        "Quais assinaturas eu pago?",
        "Vou estourar algum orçamento?",
        "O que vence esta semana?",
        "Como estão minhas metas? Quanto preciso guardar por mês?",
        "Quanto gastei com iFood nos últimos 3 meses?",
        "Registre um gasto de R$ 45 no mercado hoje",
        "Me dá 3 dicas para economizar com base nos meus gastos",
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            if entries.isEmpty { welcome }
                            ForEach(entries) { entry in
                                MessageBubble(entry: entry).id(entry.id)
                            }
                            if assistant.isThinking {
                                ThinkingBubble(status: assistant.status).id("thinking")
                            }
                        }
                        .padding()
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onAppear { scrollToBottom(proxy, animated: false) }
                    .onChange(of: entries.count) { _, _ in scrollToBottom(proxy) }
                    .onChange(of: assistant.isThinking) { _, _ in scrollToBottom(proxy) }
                }
                inputBar
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Grana IA")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !entries.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { confirmClear = true } label: { Image(systemName: "square.and.pencil") }
                    }
                }
            }
            .confirmationDialog("Começar uma nova conversa?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Apagar histórico", role: .destructive) { assistant.clearHistory(context: context) }
            }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Color.accentColor.gradient, in: Circle())
                VStack(alignment: .leading) {
                    Text("Oi! Eu sou o Grana 👋").font(.title3.bold())
                    Text("Sua IA financeira pessoal").foregroundStyle(.secondary)
                }
            }
            Text("Pergunte qualquer coisa sobre seu dinheiro, em linguagem normal. Eu olho suas transações, orçamentos e assinaturas para responder.")
                .font(.subheadline)
            ForEach(suggestions, id: \.self) { s in
                Button { send(s) } label: {
                    Text(s)
                        .font(.subheadline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 8)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Pergunte sobre seu dinheiro…", text: $input, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Button { send(input) } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 34))
                    .symbolRenderingMode(.hierarchical)
            }
            .disabled(input.trimmed.isEmpty || assistant.isThinking)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func send(_ text: String) {
        let question = text.trimmed
        guard !question.isEmpty, !assistant.isThinking else { return }
        input = ""
        Task { await assistant.send(question, context: context) }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool = true) {
        let action = {
            if assistant.isThinking {
                proxy.scrollTo("thinking", anchor: .bottom)
            } else if let last = entries.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
        if animated { withAnimation(.easeOut(duration: 0.25), action) } else { action() }
    }
}

struct MessageBubble: View {
    let entry: ChatEntry

    private var isUser: Bool { entry.role == "user" }

    private var attributed: AttributedString {
        (try? AttributedString(markdown: entry.text,
                               options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(entry.text)
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isUser {
                Spacer(minLength: 48)
            } else {
                Image(systemName: entry.role == "error" ? "exclamationmark.triangle.fill" : "sparkles")
                    .font(.caption)
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background((entry.role == "error" ? Color.orange : Color.accentColor).gradient, in: Circle())
            }
            Text(attributed)
                .textSelection(.enabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .foregroundStyle(isUser ? Color.white : Color.primary)
                .background(isUser ? Color.accentColor : Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            if !isUser { Spacer(minLength: 32) }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
    }
}

struct ThinkingBubble: View {
    let status: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.caption)
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color.accentColor.gradient, in: Circle())
                .symbolEffect(.pulse)
            HStack(spacing: 8) {
                ProgressView()
                Text(status.isEmpty ? "Pensando…" : status)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            Spacer()
        }
    }
}
