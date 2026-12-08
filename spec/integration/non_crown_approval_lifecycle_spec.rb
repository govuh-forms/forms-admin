require "rails_helper"

RSpec.describe "Non-Crown Forms participation lifecycle", type: :model do
  let!(:organisation) { create(:organisation) }
  let!(:recording_admin) { create(:user, organisation:, role: :super_admin, has_access: true) }
  let!(:signatory) { create(:user, organisation:, role: :organisation_admin, has_access: true) }

  def approve_participation(reference)
    NonCrownOrganisationApproval.create!(
      organisation:,
      recorded_by: recording_admin,
      authority_reference: reference,
      authorising_officer_name: "QA institutional officer",
      authority_scope: "QA permission to test GOV.UH Forms agreement lifecycle",
      approved_on: Date.current,
      authority_confirmed: "1",
    )
  end

  def accept_agreement(approval)
    MouSignature.create!(
      user: signatory,
      organisation:,
      agreement_type: :non_crown,
      agreed: "1",
      authority_confirmed: true,
      signatory_capacity: "Authorised organisation administrator",
      accepted_document_version: MouSignature::CURRENT_NON_CROWN_EDITION,
      document_sha256: MouSignature.current_non_crown_document_sha256,
      non_crown_organisation_approval: approval,
    )
  end

  it "rejects a participation approval until the organisation has verified non-Crown status" do
    approval = NonCrownOrganisationApproval.new(
      organisation:,
      recorded_by: recording_admin,
      authority_reference: "QA-ENTRY-001",
      authorising_officer_name: "QA institutional officer",
      authority_scope: "QA permission to test GOV.UH Forms agreement lifecycle",
      approved_on: Date.current,
      authority_confirmed: "1",
    )
    expect(approval).to be_invalid
    expect(organisation.authorised_to_publish_forms?).to be(false)
  end

  context "with a verified non-Crown classification" do
    before do
      OrganisationClassification.create!(
        organisation:,
        recorded_by: recording_admin,
        status: :non_crown,
        authority_reference: "QA-STATUS-20261208",
        authorising_officer_name: "QA institutional officer",
        effective_on: Date.current,
        evidence_checked: "1",
      )
    end

    it "requires a current agreement in addition to an approval" do
      approval = approve_participation("QA-APPROVAL-001")
      expect(organisation.current_non_crown_agreement?).to be(false)
      expect(organisation.authorised_to_publish_forms?).to be(false)

      signature = accept_agreement(approval)
      expect(signature).to be_persisted
      expect(organisation.reload.current_non_crown_agreement?).to be(true)
      expect(organisation.authorised_to_publish_forms?).to be(true)
    end

    it "preserves previous signatures through revocation and reapproval without reusing acceptance" do
      first_approval = approve_participation("QA-APPROVAL-001")
      first_signature = accept_agreement(first_approval)

      first_approval.revoke!(
        actor: recording_admin,
        reason: "QA approval withdrawn for lifecycle test",
        authority_reference: "QA-REVOCATION-001",
        authorising_officer_name: "QA institutional officer",
        decided_on: Date.current.iso8601,
      )

      expect(organisation.reload.current_non_crown_agreement?).to be(false)
      expect(organisation.authorised_to_publish_forms?).to be(false)
      expect(first_signature.reload).to be_persisted

      renewed_approval = approve_participation("QA-APPROVAL-002")
      expect(organisation.reload.current_non_crown_agreement?).to be(false)

      renewed_signature = accept_agreement(renewed_approval)
      expect(renewed_signature).to be_persisted
      expect(organisation.reload.current_non_crown_agreement?).to be(true)
      expect(organisation.mou_signatures.non_crown.count).to eq(2)
      expect(first_signature.reload.non_crown_organisation_approval_id).to eq(first_approval.id)
      expect(renewed_signature.non_crown_organisation_approval_id).to eq(renewed_approval.id)
    end
    it "archives an already-published form when participation is revoked" do
      approval = approve_participation("QA-APPROVAL-LIVE-001")
      accept_agreement(approval)
      group = create(:group, organisation:, creator: signatory)
      form = create(:form, :live)
      GroupForm.create!(form:, group:)

      expect(form.reload.has_live_version).to be(true)
      expect(FormDocument.where(form:, tag: "live")).to exist

      archived_ids = approval.revoke!(
        actor: recording_admin,
        reason: "QA institution withdrew participation",
        authority_reference: "QA-REVOCATION-LIVE-001",
        authorising_officer_name: "QA institutional officer",
        decided_on: Date.current.iso8601,
      )

      expect(archived_ids).to include(form.id)
      expect(form.reload).to be_archived
      expect(FormDocument.where(form:, tag: "live")).not_to exist
      expect(FormDocument.where(form:, tag: "archived")).to exist
      expect(organisation.reload.authorised_to_publish_forms?).to be(false)
    end

  end
end
