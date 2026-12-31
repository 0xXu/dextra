import SwiftUI

struct SettingsView: View {
    let session: Session
    @Binding var enabled: Bool
    @Binding var settings: MenuSettings

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                GeneralView(session: session)
                SetupView(session: session, enabled: $enabled, settings: $settings)
                BackupView(settings: $settings)
            }
            .frame(maxWidth: 780).frame(maxWidth: .infinity)
            .padding(.horizontal, 28).padding(.top, 14).padding(.bottom, 28)
        }
    }
}
