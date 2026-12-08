require "rails_helper"

RSpec.describe "Crown Forms agreement acceptance", type: :model do
  let!(:organisation) { create(:organisation) }
  let!(:recording_admin) { create(:user, organisation:, role: :super_admin, has_access: true) }
  let!(:signatory) { create(:user, organisation:, role: :organisation_admin, has_access: true) }

  def recorded_status(status)
    OrganisationClassification.create!(
      organisation:,
      recorded_by: recording_admin,
      status:,
      authority_reference: "QA-CROWN-STATUS-20261208",
      authorising_officer_name: "QA verifying officer",
      effective_on: Date.current,
      evidence_checked: "1",
    )
  end

  def memorandum
    MouSignature.new(
      user: signatory,
      organisation:,
      agreement_type: :crown,
      agreed: "1",
      authority_confirmed: true,
      signatory_capacity: "Authorised organisation administrator",
      accepted_document_version: MouSignature::CURRENT_CROWN_EDITION,
      document_sha256: MouSignature.current_crown_document_sha256,
    )
  end

  it "refuses Crown acceptance when institutional status has not been verified" do
    expect(organisation.crown_body?).to be(false)
    expect(organisation.authorised_to_publish_forms?).to be(false)
    expect(memorandum).to be_invalid
    expect(organisation.mou_signatures.crown.count).to eq(0)
  end

  it "requires verified Crown status and an accepted current memorandum" do
    recorded_status(:crown)

    expect(organisation.reload.crown_body?).to be(true)
    expect(organisation.authorised_to_publish_forms?).to be(false)

    signature = memorandum
    expect(signature.save).to be(true), signature.errors.full_messages.join(", ")
    expect(signature).to be_persisted
    expect(organisation.reload.current_crown_agreement?).to be(true)
    expect(organisation.authorised_to_publish_forms?).to be(true)
  end

  it "never accepts a Crown memorandum for a verified non-Crown body" do
    recorded_status(:non_crown)

    expect(organisation.reload.non_crown_body?).to be(true)
    expect(memorandum).to be_invalid
    expect(organisation.current_crown_agreement?).to be(false)
    expect(organisation.authorised_to_publish_forms?).to be(false)
  end
end
