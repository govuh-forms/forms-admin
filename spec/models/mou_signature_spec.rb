require "rails_helper"

RSpec.describe MouSignature, type: :model do
  let!(:organisation) { create(:organisation) }
  let!(:recording_admin) { create(:user, organisation:, role: :super_admin, has_access: true) }
  let!(:signatory) { create(:user, organisation:, role: :organisation_admin, has_access: true) }

  before do
    OrganisationClassification.create!(
      organisation:,
      recorded_by: recording_admin,
      status: :crown,
      authority_reference: "QA-CROWN-STATUS-20261208",
      authorising_officer_name: "QA institutional verifier",
      effective_on: Date.current,
      evidence_checked: "1",
    )
  end

  let(:signature_attributes) do
    {
      user: signatory,
      organisation:,
      agreement_type: :crown,
      agreed: "1",
      authority_confirmed: true,
      signatory_capacity: "Organisation administrator authorised to accept",
      accepted_document_version: described_class::CURRENT_CROWN_EDITION,
      document_sha256: described_class.current_crown_document_sha256,
    }
  end
  let(:mou_signature) { described_class.new(signature_attributes) }

  it "accepts a fully evidenced current Crown memorandum" do
    expect(mou_signature).to be_valid
    expect(mou_signature.save).to be(true)
  end

  it "requires a signatory" do
    mou_signature.user = nil
    expect(mou_signature).to be_invalid
    expect(mou_signature.errors[:user]).to be_present
  end

  it "requires express acceptance" do
    mou_signature.agreed = false
    expect(mou_signature).to be_invalid
    expect(mou_signature.errors[:agreed]).to include("You must accept the agreement")
  end

  it "requires an authorised signatory capacity" do
    mou_signature.signatory_capacity = nil
    expect(mou_signature).to be_invalid
    expect(mou_signature.errors[:signatory_capacity]).to be_present
  end

  it "requires the current agreement document hash" do
    mou_signature.document_sha256 = "a" * 64
    expect(mou_signature).to be_invalid
    expect(mou_signature.errors[:document_sha256]).to include("does not match the current agreement")
  end

  it "does not allow a Crown signature to be accepted without an organisation" do
    mou_signature.organisation = nil
    expect(mou_signature).to be_invalid
    expect(mou_signature.errors[:base]).to include("Acceptance requires a currently approved organisation and an authorised signatory")
  end

  it "does not permit the Crown agreement to be used as a non-Crown acceptance" do
    mou_signature.agreement_type = :non_crown
    expect(mou_signature).to be_invalid
  end

  describe ".add_mou_signature_organisation" do
    it "restores the organisation reference for a genuine existing legacy signature" do
      record = described_class.create!(signature_attributes)
      record.update_column(:organisation_id, nil)
      expect(record.reload.organisation_id).to be_nil

      described_class.add_mou_signature_organisation(signatory)

      expect(record.reload.organisation_id).to eq(organisation.id)
    end

    it "does not change a correctly assigned historical signature" do
      record = described_class.create!(signature_attributes)
      described_class.add_mou_signature_organisation(signatory)
      expect(record.reload.organisation_id).to eq(organisation.id)
    end
  end
end
