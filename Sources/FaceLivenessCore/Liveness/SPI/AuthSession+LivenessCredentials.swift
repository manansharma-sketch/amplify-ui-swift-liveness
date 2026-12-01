//
// Copyright Amazon.com Inc. or its affiliates.
// All Rights Reserved.
//
// SPDX-License-Identifier: Apache-2.0
//

import Amplify
import AWSPluginsCore
import Foundation

// Fitpass fork: copy of the AWS-credentials part of `AuthSession.resolveAWSCredentials()` from
// amplify-swift 2.63.0 (AmplifyPlugins/Core/AWSPluginsCore/Auth/AuthSession+CredentialResolution.swift).
// That helper is `package` access, so code outside amplify-swift can't call it. Same behaviour and
// errors: the session's own `AuthError`, `invalidState` when signed out, otherwise `configuration`.
extension AuthSession {

    /// The session's AWS credentials, or the reason it has none.
    func resolveAWSCredentials() throws -> AWSCredentials {
        guard let provider = self as? AuthAWSCredentialsProvider else {
            throw missingAWSCredentialsError()
        }
        return try provider.getAWSCredentials().get()
    }

    private func missingAWSCredentialsError() -> AuthError {
        guard isSignedIn else {
            return .invalidState(
                "There is no signed-in user, and the Auth session does not include AWS credentials.",
                """
                Sign in before making a request that requires AWS credentials. To make the request as a \
                guest, configure an identity pool that allows unauthenticated identities.
                """
            )
        }
        if self is AuthCognitoTokensProvider {
            return .configuration(
                """
                The Auth session includes user pool tokens but no AWS credentials: its type, \(type(of: self)), \
                does not conform to AuthAWSCredentialsProvider (usually because no identity pool is configured).
                """,
                """
                Add an identity pool to the Auth configuration, or use a user pool authorization mode for \
                this request.
                """
            )
        }
        return .configuration(
            """
            The Auth session does not include AWS credentials: its type, \(type(of: self)), does not conform to \
            AuthAWSCredentialsProvider.
            """,
            """
            Configure an Auth plugin whose session vends AWS credentials, such as AWSCognitoAuthPlugin with an \
            identity pool.
            """
        )
    }
}
