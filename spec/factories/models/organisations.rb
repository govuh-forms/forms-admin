FactoryBot.define do
  factory :organisation do
    govuk_content_id { nil }
    sequence(:slug) { |n| "test-org-#{n}" }
    name { slug.titleize }
    abbreviation { name.split.collect(&:chr).join }
    internal { false }
    closed { false }

    trait :with_signed_mou do
      after(:build) do |organisation|
        # This is a fictional test acceptance. It must satisfy the same Crown
        # agreement checks as a real authorised organisational signatory.
        signer = build(:user, organisation:, role: :organisation_admin, has_access: true)
        organisation.mou_signatures << build(
          :mou_signature_for_organisation,
          organisation:,
          user: signer,
          agreed: "1",
          authority_confirmed: true,
          signatory_capacity: "Organisation administrator",
          accepted_document_version: MouSignature::CURRENT_CROWN_EDITION,
          document_sha256: MouSignature.current_crown_document_sha256,
        )
      end
    end

    trait :with_org_admin do
      with_signed_mou

      after(:build) do |organisation|
        organisation.users << build(:organisation_admin_user, organisation:)
      end
    end
  end
end
