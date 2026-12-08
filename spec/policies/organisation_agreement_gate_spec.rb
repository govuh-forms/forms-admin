require "rails_helper"

RSpec.describe "Organisation agreement publication gate" do
  let(:organisation) do
    double(
      "organisation",
      crown_body?: crown_status,
      non_crown_body?: non_crown_status,
      non_crown_participant?: non_crown_status,
      current_non_crown_agreement?: agreement_current,
      authorised_to_publish_forms?: publication_authorised,
    )
  end
  let(:group) { double("group", organisation:, active?: true) }
  let(:form) { double("form", group:) }
  let(:user) do
    double(
      "organisation administrator",
      super_admin?: false,
      is_organisations_admin?: true,
      is_group_admin?: true,
      groups: [group],
    )
  end
  let(:group_policy) { GroupPolicy.new(user, group) }
  let(:form_policy) { FormPolicy.new(user, form) }

  shared_examples "publication decision" do |expected|
    it "applies the same decision to group upgrade and both publication paths" do
      expect(group_policy.upgrade?).to eq(expected)
      expect(form_policy.can_make_form_live?).to eq(expected)
      expect(form_policy.can_make_language_live?).to eq(expected)
    end
  end

  context "when institutional status is unverified" do
    let(:crown_status) { false }
    let(:non_crown_status) { false }
    let(:agreement_current) { false }
    let(:publication_authorised) { false }

    include_examples "publication decision", false

    it "never infers Crown authority from an old agreement" do
      expect(organisation.crown_body?).to be(false)
      expect(group_policy.upgrade?).to be(false)
    end
  end

  context "when a Crown organisation has not accepted its current memorandum" do
    let(:crown_status) { true }
    let(:non_crown_status) { false }
    let(:agreement_current) { false }
    let(:publication_authorised) { false }

    include_examples "publication decision", false
  end

  context "when a Crown organisation has accepted its current memorandum" do
    let(:crown_status) { true }
    let(:non_crown_status) { false }
    let(:agreement_current) { false }
    let(:publication_authorised) { true }

    include_examples "publication decision", true
  end

  context "when non-Crown approval or acceptance is absent" do
    let(:crown_status) { false }
    let(:non_crown_status) { true }
    let(:agreement_current) { false }
    let(:publication_authorised) { false }

    include_examples "publication decision", false
  end

  context "when a non-Crown organisation has valid approval and agreement" do
    let(:crown_status) { false }
    let(:non_crown_status) { true }
    let(:agreement_current) { true }
    let(:publication_authorised) { true }

    include_examples "publication decision", true
  end

  context "when an agreement has been revoked" do
    let(:crown_status) { false }
    let(:non_crown_status) { true }
    let(:agreement_current) { false }
    let(:publication_authorised) { false }

    include_examples "publication decision", false
  end
end
