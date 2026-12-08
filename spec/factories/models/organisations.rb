FactoryBot.define do
  factory :organisation do
    govuk_content_id { nil }
    sequence(:slug) { |n| "test-org-#{n}" }
    name { slug.titleize }
    abbreviation { name.split.collect(&:chr).join }
    internal { false }
    closed { false }

    trait :with_signed_mou do
      # A signature is valid only for a persisted, verified institution.
      # Build-only organisations cannot acquire Crown status by inference.
      after(:create) do |organisation|
        InstitutionalAgreementFixtures.record_current_agreement!(organisation, kind: :crown)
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
