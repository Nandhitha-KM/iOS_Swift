import Foundation
import Combine
import Security
import LocalAuthentication

class AuthViewModel: ObservableObject {

    @Published var isAuthenticated = false
    @Published var errorMessage: String? = nil

    @Published var currentName = ""
    @Published var currentEmail = ""

    private let service = "SleepDiaryAuthentication"
    private let usersKey = "registeredUsers"
    private var memoryUsers: [String: (name: String, password: String)] = [:]

    private var registeredUsers: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: usersKey) as? [String: String] ?? [:] }
        set {
            UserDefaults.standard.set(newValue, forKey: usersKey)
            UserDefaults.standard.synchronize()
        }
    }

    // MARK: - Sign Up

    func signUp(
        name: String,
        email: String,
        password: String,
        confirmPassword: String
    ) -> Bool {

        let cleanName = name.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        let cleanEmail = email.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).lowercased()

        guard !cleanName.isEmpty,
              !cleanEmail.isEmpty,
              !password.isEmpty,
              !confirmPassword.isEmpty else {
            errorMessage = "Please fill in all fields."
            return false
        }

        guard cleanEmail.contains("@"),
              cleanEmail.contains(".") else {
            errorMessage = "Please enter a valid email address."
            return false
        }

        guard password.count >= 8 else {
            errorMessage = "Password must contain at least 8 characters."
            return false
        }

        guard password == confirmPassword else {
            errorMessage = "Passwords do not match."
            return false
        }

        var users = registeredUsers
        if users[cleanEmail] != nil || memoryUsers[cleanEmail] != nil {
            errorMessage = "An account with this email already exists. Please log in."
            return false
        }

        // Persist in Keychain (best-effort in previews/sandboxes) and keep in-memory session copy
        _ = savePassword(password, for: cleanEmail)
        memoryUsers[cleanEmail] = (name: cleanName, password: password)

        users[cleanEmail] = cleanName
        registeredUsers = users
        UserDefaults.standard.set(cleanName, forKey: "userName")
        UserDefaults.standard.set(cleanEmail, forKey: "userEmail")
        UserDefaults.standard.synchronize()

        currentName = cleanName
        currentEmail = cleanEmail
        errorMessage = nil

        return true
    }

    // MARK: - Login

    func login(email: String, password: String) -> Bool {

        let cleanEmail = email.trimmingCharacters(
            in: .whitespacesAndNewlines
        ).lowercased()

        guard !cleanEmail.isEmpty, !password.isEmpty else {
            errorMessage = "Please enter your email and password."
            return false
        }

        let legacyEmail = UserDefaults.standard.string(forKey: "userEmail")?.lowercased()
        let storedName = registeredUsers[cleanEmail]
            ?? memoryUsers[cleanEmail]?.name
            ?? (cleanEmail == legacyEmail ? UserDefaults.standard.string(forKey: "userName") : nil)
            ?? (cleanEmail == currentEmail.lowercased() && !currentEmail.isEmpty ? currentName : nil)

        guard let userName = storedName else {
            errorMessage = "Account not found. Please sign up first."
            return false
        }

        let savedPassword = getPassword(for: cleanEmail) ?? memoryUsers[cleanEmail]?.password
        guard let savedPassword,
              savedPassword == password else {

            errorMessage = "Incorrect password. Please try again."
            return false
        }

        UserDefaults.standard.set(userName, forKey: "userName")
        UserDefaults.standard.set(cleanEmail, forKey: "userEmail")

        currentName = userName
        currentEmail = cleanEmail
        isAuthenticated = true
        errorMessage = nil

        return true
    }

    // MARK: - Face ID

    func authenticate() {

        let activeEmail = UserDefaults.standard.string(forKey: "userEmail")
            ?? (currentEmail.isEmpty ? nil : currentEmail)

        guard let activeEmail else {
            errorMessage = "Please create an account before using Face ID."
            return
        }

        let context = LAContext()
        var error: NSError?

        guard context.canEvaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            error: &error
        ) else {
            errorMessage = "Face ID is unavailable. Please use your password."
            return
        }

        context.evaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            localizedReason: "Unlock your Sleep Diary"
        ) { [weak self] success, _ in

            DispatchQueue.main.async {

                if success {
                    self?.currentName = UserDefaults.standard.string(
                        forKey: "userName"
                    ) ?? self?.memoryUsers[activeEmail]?.name ?? ""

                    self?.currentEmail = activeEmail
                    self?.isAuthenticated = true
                    self?.errorMessage = nil
                } else {
                    self?.errorMessage = "Face ID failed. Please try again."
                }
            }
        }
    }

    // MARK: - Logout

    func logout() {
        isAuthenticated = false
        errorMessage = nil
    }

    // MARK: - Save Password in Keychain

    private func savePassword(
        _ password: String,
        for email: String
    ) -> Bool {

        let data = Data(password.utf8)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: email
        ]

        // Remove any stale Keychain item from a previous install before adding
        SecItemDelete(query as CFDictionary)

        var addQuery = query
        addQuery[kSecValueData as String] = data

        let status = SecItemAdd(
            addQuery as CFDictionary,
            nil
        )

        return status == errSecSuccess
    }

    // MARK: - Read Password from Keychain

    private func getPassword(for email: String) -> String? {

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: email,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?

        let status = SecItemCopyMatching(
            query as CFDictionary,
            &result
        )

        guard status == errSecSuccess,
              let data = result as? Data else {
            return nil
        }

        return String(data: data, encoding: .utf8)
    }
}
