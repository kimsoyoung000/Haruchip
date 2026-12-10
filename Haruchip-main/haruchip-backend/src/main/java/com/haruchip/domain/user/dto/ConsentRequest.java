package com.haruchip.domain.user.dto;

/** PUT /api/users/me/consent — Flutter LegalConsentNotifier.commitConsentToDatabase() 대체. */
public record ConsentRequest(
        boolean serviceTermsAgreed,
        boolean privacyPolicyAgreed,
        boolean marketingAgreed
) {
}
