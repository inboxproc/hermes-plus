import Foundation

struct HealthResponse: Decodable {
    /// Modern Hermes answers `{"ok": true, "version": ...}`.
    let ok: Bool?
    /// Older builds answered `{"status": "ok"}`. Both are accepted.
    let status: String?
    let sessions: Int?
    let activeStreams: Int?
    let uptimeSeconds: Double?

    /// Healthy if either shape says so. An unknown shape is NOT healthy — the
    /// caller must not treat a random JSON document as a Hermes server.
    var isHealthy: Bool {
        if ok == true { return true }
        if let status, status.lowercased() == "ok" { return true }
        return false
    }

    init(
        ok: Bool? = nil,
        status: String? = nil,
        sessions: Int? = nil,
        activeStreams: Int? = nil,
        uptimeSeconds: Double? = nil
    ) {
        self.ok = ok
        self.status = status
        self.sessions = sessions
        self.activeStreams = activeStreams
        self.uptimeSeconds = uptimeSeconds
    }
}

struct AuthStatusResponse: Decodable {
    let authEnabled: Bool?
    let loggedIn: Bool?
    /// Finer-grained capabilities newer servers report. All optional so older
    /// servers that omit them decode unchanged. `password_auth_enabled == false`
    /// (and only an explicit false) marks a passkey-only server we can't sign
    /// into yet (#255); a missing value means "unknown" → treat as today.
    let passwordAuthEnabled: Bool?
    let passkeysEnabled: Bool?
    let passwordlessEnabled: Bool?
    /// Set when the server offers single sign-on. `is_auth_enabled()` upstream
    /// covers password, OIDC *and* trusted-header, so "auth on, password off"
    /// on its own never meant passkeys (#3).
    let oidcEnabled: Bool?
    /// Set when an identity proxy in front of the server authenticates the
    /// request (Cloudflare Access, Authentik). Present only when that mode is
    /// on, so nil means "not that kind of server".
    let trustedAuthEnabled: Bool?

    /// The server already considers this client signed in. Trusted-header
    /// deployments authenticate at the proxy, so there is no credential for the
    /// app to send and no login step to perform.
    var isAlreadySignedIn: Bool { loggedIn == true }

    init(
        authEnabled: Bool? = nil,
        loggedIn: Bool? = nil,
        passwordAuthEnabled: Bool? = nil,
        passkeysEnabled: Bool? = nil,
        passwordlessEnabled: Bool? = nil,
        oidcEnabled: Bool? = nil,
        trustedAuthEnabled: Bool? = nil
    ) {
        self.authEnabled = authEnabled
        self.loggedIn = loggedIn
        self.passwordAuthEnabled = passwordAuthEnabled
        self.passkeysEnabled = passkeysEnabled
        self.passwordlessEnabled = passwordlessEnabled
        self.oidcEnabled = oidcEnabled
        self.trustedAuthEnabled = trustedAuthEnabled
    }
}

struct LoginResponse: Decodable {
    let ok: Bool?
    let message: String?
    let error: String?
}

/// One auth provider the dashboard advertises via `GET /api/auth/providers`.
/// Public (no session needed): this is how the app discovers how to sign in.
struct AuthProviderInfo: Decodable, Equatable {
    let name: String
    let displayName: String?
    let supportsPassword: Bool?

    init(name: String, displayName: String? = nil, supportsPassword: Bool? = nil) {
        self.name = name
        self.displayName = displayName
        self.supportsPassword = supportsPassword
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case displayName
        case supportsPassword
        // Fallbacks for decoders WITHOUT `.convertFromSnakeCase`.
        case displayNameSnake = "display_name"
        case supportsPasswordSnake = "supports_password"
    }

    /// The shared decoder uses `.convertFromSnakeCase`, which rewrites
    /// `supports_password` → `supportsPassword` BEFORE key matching. Declaring a
    /// `CodingKey` raw value of `supports_password` therefore never matched, the
    /// optional decoded as nil, and a password-capable server was reported as
    /// "This server does not support password sign-in". Read the camelCase key
    /// first and keep the snake_case one only for plain decoders.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
            ?? container.decodeIfPresent(String.self, forKey: .displayNameSnake)
        supportsPassword = try container.decodeIfPresent(Bool.self, forKey: .supportsPassword)
            ?? container.decodeIfPresent(Bool.self, forKey: .supportsPasswordSnake)
    }
}

struct AuthProvidersResponse: Decodable {
    let providers: [AuthProviderInfo]

    /// The password provider (e.g. ``basic``), if the server offers one.
    var passwordProvider: AuthProviderInfo? {
        providers.first { $0.supportsPassword == true }
    }

    /// The server already considers this client signed in (trusted-header proxy).
    /// Then no credential is needed and the server can be saved without a login step.
    var isAlreadySignedIn: Bool

    init(providers: [AuthProviderInfo], isAlreadySignedIn: Bool = false) {
        self.providers = providers
        self.isAlreadySignedIn = isAlreadySignedIn
    }

    private enum CodingKeys: String, CodingKey {
        case providers
        case isAlreadySignedIn
        // Fallback for decoders WITHOUT `.convertFromSnakeCase`.
        case isAlreadySignedInSnake = "is_already_signed_in"
    }

    /// The server sends `providers` and, for proxy-authenticated deploys, may send
    /// `is_already_signed_in`. The camelCase key comes first because the shared
    /// decoder rewrites snake_case before key matching.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        providers = try container.decode([AuthProviderInfo].self, forKey: .providers)
        isAlreadySignedIn = try container.decodeIfPresent(Bool.self, forKey: .isAlreadySignedIn)
            ?? container.decodeIfPresent(Bool.self, forKey: .isAlreadySignedInSnake)
            ?? false
    }
}
