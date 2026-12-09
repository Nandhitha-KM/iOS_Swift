import Foundation
import LocalAuthentication

class BiometricService {

    func authenticate(
        completion: @escaping (Bool, String?) -> Void
    ) {

        let context = LAContext()
        var error: NSError?

        // Check Face ID availability
        guard context.canEvaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            error: &error
        ) else {

            DispatchQueue.main.async {
                completion(
                    false,
                    error?.localizedDescription ?? "Face ID is not available"
                )
            }

            return
        }

        // Authenticate using Face ID
        context.evaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            localizedReason: "Login to your Sleep Diary account"
        ) { success, authenticationError in

            DispatchQueue.main.async {

                if success {
                    completion(true, nil)
                } else {
                    completion(
                        false,
                        authenticationError?.localizedDescription
                            ?? "Face ID authentication failed"
                    )
                }
            }
        }
    }
}
