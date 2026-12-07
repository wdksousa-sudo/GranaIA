import SwiftUI
import SwiftData

struct OnboardingView: View {
    @AppStorage(PrefKey.didOnboard) private var didOnboard = false
    @AppStorage(PrefKey.userName) private var userName = ""
    @Environment(\.modelContext) private var context
    @State private var page = 0

    private let pages: [(icon: String, title: String, text: String)] = [
        ("sparkles", "Sua IA financeira",
         "Converse sobre seu dinheiro como numa mensagem: \"quanto gastei com delivery?\", \"vou fechar o mês no azul?\""),
        ("building.columns.fill", "Todos os bancos num lugar só",
         "Conecte suas contas via Open Finance (Meu Pluggy) ou importe extratos OFX. Tudo é categorizado sozinho."),
        ("bell.badge.fill", "Alertas e assinaturas",
         "Orçamentos com avisos, projeção do mês e detecção automática de assinaturas esquecidas."),
        ("lock.shield.fill", "Privado de verdade",
         "Seus dados ficam no seu iPhone, protegidos por Face ID. Sem servidor no meio."),
    ]

    var body: some View {
        VStack(spacing: 24) {
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { i in
                    VStack(spacing: 20) {
                        Spacer()
                        Image(systemName: pages[i].icon)
                            .font(.system(size: 64))
                            .foregroundStyle(Color.accentColor.gradient)
                            .frame(height: 90)
                        Text(pages[i].title)
                            .font(.largeTitle.bold())
                            .multilineTextAlignment(.center)
                        Text(pages[i].text)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        Spacer()
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            VStack(spacing: 12) {
                if page == pages.count - 1 {
                    TextField("Como posso te chamar?", text: $userName)
                        .textContentType(.givenName)
                        .padding()
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    Button {
                        SampleData.load(into: context)
                        didOnboard = true
                    } label: {
                        Text("Explorar com dados de exemplo").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Button("Começar do zero") { didOnboard = true }
                        .controlSize(.large)
                } else {
                    Button {
                        withAnimation { page += 1 }
                    } label: {
                        Text("Continuar").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Button("Pular") { withAnimation { page = pages.count - 1 } }
                        .controlSize(.large)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }
}
