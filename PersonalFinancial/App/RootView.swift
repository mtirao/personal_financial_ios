import SwiftUI

/// Login or the app, depending on the BFF session (checked at launch).
struct RootView: View {
    @Environment(SessionStore.self) private var session

    var body: some View {
        Group {
            switch session.state {
            case .checking:
                ProgressView()
                    .controlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .signedOut:
                LoginView()
                    .transition(.opacity)
            case .signedIn(let user):
                // .id: a new user gets a fresh model (no previous user's data).
                ExpensesView(model: ExpensesModel(session: session))
                    .id(user.id)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: session.state)
        .task { await session.restore() }
    }
}
