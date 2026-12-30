import Foundation
import RingStatsCore
import RingStatsOura

/// The one place the app names a provider module. Everything else works
/// through `HealthProvider` and `ProviderDescriptor`, and a test keeps the
/// `RingStatsOura` import confined to this file. There is one provider
/// today; a second one is added to `all`, along with the control that saves
/// the choice under `storageKey`.
enum ProviderRegistry {
    struct Registration: Sendable {
        let descriptor: ProviderDescriptor
        let make: @MainActor @Sendable () -> any HealthProvider
    }

    static let storageKey = "provider"

    static let oura = Registration(descriptor: OuraProvider.descriptor) { OuraProvider() }
    static let all = [oura]

    /// The saved provider. No choice, or one this version does not know,
    /// means Oura, so existing connections keep working.
    static func resolve(_ storedID: String?, in registrations: [Registration] = all) -> Registration {
        registrations.first { $0.descriptor.id.rawValue == storedID } ?? oura
    }

    static var selected: Registration {
        resolve(UserDefaults.standard.string(forKey: storageKey))
    }
}
