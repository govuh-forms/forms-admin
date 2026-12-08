# First-party QA fixtures only. They record simulated institutional decisions
# in the isolated test database; no Crown status is inferred in the application.
module InstitutionalAgreementFixtures
  def self.record_current_agreement!(organisation, kind: :crown, signed_at: Time.current, renew: false)
    raise ArgumentError, "Persist a test organisation first" unless organisation.persisted?

    status = organisation.organisation_classification
    if status && status.status != kind.to_s
      raise ArgumentError, "Cannot change an existing institutional classification"
    end

    recorder = status&.recorded_by ||
      FactoryBot.create(:user, organisation:, role: :super_admin, has_access: true)

    unless status
      OrganisationClassification.create!(
        organisation:,
        recorded_by: recorder,
        status: kind,
        authority_reference: "QA-VERIFIED-STATUS-#{organisation.id}",
        authorising_officer_name: "QA institutional verifier",
        effective_on: [signed_at.to_date, Date.current].min,
        evidence_checked: "1",
      )
    end

    approval = nil
    if kind == :non_crown
      # Reload the association after earlier approvals: Active Record may still
      # have cached the absence of an approval from the first call.
      approval = organisation.reload.active_non_crown_approval
      if approval && renew
        approval.revoke!(
          actor: recorder,
          reason: "QA participation renewal",
          authority_reference: "QA-RENEWAL-#{organisation.id}",
          authorising_officer_name: "QA institutional verifier",
          decided_on: Date.current.iso8601,
        )
        approval = nil
      end

      approval ||= NonCrownOrganisationApproval.create!(
        organisation:,
        recorded_by: recorder,
        authority_reference: "QA-APPROVAL-#{organisation.id}-#{SecureRandom.hex(4)}",
        authorising_officer_name: "QA institutional verifier",
        authority_scope: "QA test agreement acceptance and organisational reporting",
        approved_on: [signed_at.to_date, Date.current].min,
        authority_confirmed: "1",
      )
    end

    signatory = organisation.users.find_by(role: :organisation_admin, has_access: true) ||
      FactoryBot.create(:user, organisation:, role: :organisation_admin, has_access: true)

    edition = kind == :crown ? MouSignature::CURRENT_CROWN_EDITION : MouSignature::CURRENT_NON_CROWN_EDITION
    digest = kind == :crown ? MouSignature.current_crown_document_sha256 : MouSignature.current_non_crown_document_sha256

    MouSignature.create!(
      organisation:,
      user: signatory,
      agreement_type: kind,
      agreed: "1",
      authority_confirmed: true,
      signatory_capacity: "QA authorised organisation administrator",
      accepted_document_version: edition,
      document_sha256: digest,
      non_crown_organisation_approval: approval,
      created_at: signed_at,
    )
  end
end
