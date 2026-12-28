import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

/// OAuth 2.0 per app installate (PKCE), con un client iOS creato in Google Cloud Console.
/// Ogni login = un canale: Google chiede quale account e quale canale/brand account autorizzare,
/// quindi puoi collegare quanti account e canali vuoi. I token stanno nel Portachiavi, mai nel cloud.
@MainActor
final class GoogleAuth: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = GoogleAuth()
    /// La sessione va tenuta in vita finche' il login non finisce.
    private var authSession: ASWebAuthenticationSession?

    /// Client ID iOS, es. "1234-abcd.apps.googleusercontent.com" (Impostazioni dell'app).
    var clientId: String { UserDefaults.standard.string(forKey: "googleClientId") ?? "" }
    /// Schema di ritorno = client ID rovesciato: "com.googleusercontent.apps.1234-abcd"
    var redirectScheme: String {
        "com.googleusercontent.apps." + clientId.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
    }
    var redirectURI: String { redirectScheme + ":/oauthredirect" }

    static let scopes = [
        "https://www.googleapis.com/auth/youtube.upload",
        // gestione del canale (descrizione, parole chiave, copertina): con account collegati prima va ricollegato l'account
        "https://www.googleapis.com/auth/youtube",
        "https://www.googleapis.com/auth/youtube.readonly",
        "openid", "email",
    ]

    struct Tokens: Codable {
        var accessToken: String
        var refreshToken: String
        var expiry: Date
        var email: String
        /// Permessi dati davvero dall'utente (facoltativo: gli accessi vecchi non ce l'hanno).
        var permessi: String? = nil
        func ha(_ permesso: String) -> Bool { permessi?.split(separator: " ").contains { $0 == permesso } == true }
        var conOre: Bool { ha(PartnerDati.permesso) }
    }
    /// I sottotitoli chiedono un permesso in piu' (YouTubeExtra.permessoSottotitoli).
    static func puoSottotitoli(_ c: Channel) -> Bool { Keychain.load(c.id)?.ha(YouTubeExtra.permessoSottotitoli) ?? false }
    /// Permessi facoltativi gia' dati per questi canali: un accesso nuovo prende il posto del vecchio, quindi si richiedono insieme per non perderli.
    static func facoltativi(_ canali: [Channel]) -> [String] {
        let dati = canali.compactMap { Keychain.load($0.id) }
        return [YouTubeExtra.permessoSottotitoli, PartnerDati.permesso].filter { p in dati.contains { $0.ha(p) } }
    }

    enum AuthError: LocalizedError {
        case missingClientId, cancelled, failed(String)
        var errorDescription: String? {
            switch self {
            case .missingClientId: "Inserisci il Client ID iOS di Google nelle Impostazioni."
            case .cancelled: "Accesso annullato."
            case .failed(let s): "Accesso non riuscito: \(s)"
            }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
    }

    /// Apre il login Google e restituisce i token del canale scelto. `inPiu`: permessi facoltativi (ore guardate, sottotitoli e commenti).
    func signIn(inPiu: [String] = []) async throws -> Tokens {
        guard !clientId.isEmpty else { throw AuthError.missingClientId }
        let verifier = Self.randomURLSafe(64)
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        let state = Self.randomURLSafe(24)
        var c = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        c.queryItems = [
            .init(name: "client_id", value: clientId),
            .init(name: "redirect_uri", value: redirectURI),
            .init(name: "response_type", value: "code"),
            .init(name: "scope", value: (Self.scopes + inPiu.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }).joined(separator: " ")),
            .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: state),
            .init(name: "access_type", value: "offline"),
            // select_account: permette di scegliere ogni volta un account/canale diverso
            .init(name: "prompt", value: "select_account consent"),
        ]
        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let session = ASWebAuthenticationSession(url: c.url!, callbackURLScheme: redirectScheme) { url, error in
                if let url { cont.resume(returning: url) }
                else if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin { cont.resume(throwing: AuthError.cancelled) }
                else { cont.resume(throwing: AuthError.failed(error?.localizedDescription ?? "nessuna risposta")) }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = true // nessun cookie condiviso: facile cambiare account
            self.authSession = session
            if !session.start() {
                cont.resume(throwing: AuthError.failed("il login Google non si e' aperto: riprova con l'app in primo piano"))
            }
        }
        authSession = nil
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard items.first(where: { $0.name == "state" })?.value == state,
              let code = items.first(where: { $0.name == "code" })?.value
        else { throw AuthError.failed(items.first(where: { $0.name == "error" })?.value == "access_denied" ? "non hai dato il permesso. Riprova e tocca Consenti" : "Google non ha completato l'accesso: riprova") }

        let json = try await tokenRequest([
            "code": code, "client_id": clientId, "redirect_uri": redirectURI,
            "grant_type": "authorization_code", "code_verifier": verifier,
        ])
        guard let access = json["access_token"] as? String, let refresh = json["refresh_token"] as? String else {
            throw AuthError.failed("Google non ha completato l'accesso: riprova")
        }
        let email = Self.emailFromIdToken(json["id_token"] as? String) ?? ""
        return Tokens(accessToken: access, refreshToken: refresh,
                      expiry: Date().addingTimeInterval((json["expires_in"] as? Double ?? 3600) - 60), email: email, permessi: json["scope"] as? String)
    }

    /// Token valido per un canale: lo rinnova se scaduto.
    func accessToken(for channel: Channel) async throws -> String {
        guard var t = Keychain.load(channel.id) else { throw AuthError.failed("canale non collegato") }
        if t.expiry > Date() { return t.accessToken }
        let json = try await tokenRequest([
            "client_id": clientId, "refresh_token": t.refreshToken, "grant_type": "refresh_token",
        ])
        guard let access = json["access_token"] as? String else { throw AuthError.failed("Google non ha rinnovato l'accesso: riprova, o ricollega il canale in Canali") }
        t.accessToken = access
        t.expiry = Date().addingTimeInterval((json["expires_in"] as? Double ?? 3600) - 60)
        Keychain.save(t, for: channel.id)
        return access
    }

    private func tokenRequest(_ form: [String: String]) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var allowed = CharacterSet.alphanumerics; allowed.insert(charactersIn: "-._~")
        req.httpBody = form.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed)!)" }
            .joined(separator: "&").data(using: .utf8)
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw AuthError.failed("Google non risponde come dovrebbe: riprova tra poco") }
        if let err = json["error"] as? String {
            if err == "invalid_grant" {
                throw AuthError.failed("accesso Google scaduto o revocato: ricollega il canale (Canali > Collega un canale YouTube). Per non farlo scadere ogni 7 giorni metti l'app Google in produzione (vedi Configura YouTube).")
            }
            throw AuthError.failed(err.contains("client") ? "il Client ID non va bene: ricontrollalo in Impostazioni > Configura YouTube" : "Google ha detto no (\(err)): riprova, o ricollega il canale in Canali")
        }
        return json
    }

    private static func randomURLSafe(_ n: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: n)
        _ = SecRandomCopyBytes(kSecRandomDefault, n, &bytes)
        return Data(bytes).base64URL
    }

    private static func emailFromIdToken(_ jwt: String?) -> String? {
        guard let part = jwt?.split(separator: ".").dropFirst().first else { return nil }
        var s = String(part).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while s.count % 4 != 0 { s += "=" }
        guard let d = Data(base64Encoded: s), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return o["email"] as? String
    }
}

extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Portachiavi: un elemento per canale.
enum Keychain {
    private static func query(_ id: UUID) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "CanaliAI.youtube", kSecAttrAccount as String: id.uuidString]
    }
    @discardableResult
    static func save(_ t: GoogleAuth.Tokens, for id: UUID) -> Bool {
        SecItemDelete(query(id) as CFDictionary)
        var q = query(id)
        q[kSecValueData as String] = try? JSONEncoder().encode(t)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(q as CFDictionary, nil)
        if status != errSecSuccess {
            // Portachiavi non disponibile (succede in alcune installazioni con LiveContainer): file protetto nell'app
            AppStore.diary("Portachiavi non disponibile (\(status)): uso il file protetto")
            return FileTokens.save(t, for: id)
        }
        return true
    }
    static func load(_ id: UUID) -> GoogleAuth.Tokens? {
        var q = query(id)
        q[kSecReturnData as String] = true
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return FileTokens.load(id) }
        return try? JSONDecoder().decode(GoogleAuth.Tokens.self, from: d)
    }
    static func delete(_ id: UUID) { SecItemDelete(query(id) as CFDictionary); FileTokens.delete(id) }
}

/// Riserva se il Portachiavi non e' disponibile: file nell'app con protezione completa di iOS
/// (cifrato finche' il telefono e' bloccato), escluso dai backup.
enum FileTokens {
    private static func url(_ id: UUID) -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("tokens", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var d = dir; var rv = URLResourceValues(); rv.isExcludedFromBackup = true; try? d.setResourceValues(rv)
        return dir.appendingPathComponent(id.uuidString + ".json")
    }
    static func save(_ t: GoogleAuth.Tokens, for id: UUID) -> Bool {
        guard let d = try? JSONEncoder().encode(t) else { return false }
        return (try? d.write(to: url(id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }
    static func load(_ id: UUID) -> GoogleAuth.Tokens? {
        guard let d = try? Data(contentsOf: url(id)) else { return nil }
        return try? JSONDecoder().decode(GoogleAuth.Tokens.self, from: d)
    }
    static func delete(_ id: UUID) { try? FileManager.default.removeItem(at: url(id)) }
}
