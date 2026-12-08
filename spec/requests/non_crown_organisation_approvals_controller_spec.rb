require "rails_helper"

RSpec.describe NonCrownOrganisationApprovalsController, type: :request do
  let!(:organisation) { create(:organisation, slug: "qa-non-crown-approval") }
  let!(:recording_admin) { create(:user, organisation:, role: :super_admin, has_access: true) }
  let(:approval_params) do
    {
      non_crown_organisation_approval: {
        authority_reference: "QA-INSTITUTIONAL-APPROVAL-20261208",
        authorising_officer_name: "QA authorising officer",
        authority_scope: "QA approval for the organisation to use GOV.UH Forms",
        approved_on: Date.current.iso8601,
        authority_confirmed: "1",
      },
    }
  end
  let(:revocation_params) do
    {
      revocation_reason: "QA withdrawal of participation",
      revocation_authority_reference: "QA-REVOCATION-20261208",
      revocation_authorising_officer_name: "QA authorising officer",
      revocation_decided_on: Date.current.iso8601,
    }
  end
  let(:new_path) { new_non_crown_organisation_approval_path(organisation_id: organisation.id) }
  let(:create_path) { non_crown_organisation_approvals_path(organisation_id: organisation.id) }

  def record_status!
    OrganisationClassification.create!(
      organisation:,
      recorded_by: recording_admin,
      status: :non_crown,
      authority_reference: "QA-STATUS-20261208",
      authorising_officer_name: "QA institutional verifier",
      effective_on: Date.current,
      evidence_checked: "1",
    )
  end

  context "without administrator rights" do
    before { login_as_standard_user }

    it "denies the approval form" do
      get new_path
      expect(response).to have_http_status(:forbidden)
    end

    it "cannot approve non-Crown participation" do
      expect { post create_path, params: approval_params }.not_to change(NonCrownOrganisationApproval, :count)
      expect(response).to have_http_status(:forbidden)
    end
  end

  context "with a current super administrator" do
    before { login_as(recording_admin) }

    it "denies approval before non-Crown status is verified" do
      expect { post create_path, params: approval_params }.not_to change(NonCrownOrganisationApproval, :count)
      expect(response).to have_http_status(:forbidden)
    end

    context "for a verified non-Crown organisation" do
      before { record_status! }

      it "shows the institutional approval recording form" do
        get new_path
        expect(response).to have_http_status(:ok)
        expect(response.body).to include("Record non-Crown organisation approval")
      end

      it "records a verified participation approval" do
        expect { post create_path, params: approval_params }.to change(NonCrownOrganisationApproval, :count).by(1)
        expect(response).to redirect_to(organisation_path(organisation))
        approval = organisation.reload.active_non_crown_approval
        expect(approval.authority_reference).to eq("QA-INSTITUTIONAL-APPROVAL-20261208")
        expect(approval.recorded_by_id).to eq(recording_admin.id)
      end

      it "does not infer approval from an unchecked statement" do
        invalid = { non_crown_organisation_approval: approval_params[:non_crown_organisation_approval].merge(authority_confirmed: "0") }
        expect { post create_path, params: invalid }.not_to change(NonCrownOrganisationApproval, :count)
        expect(response).to have_http_status(:unprocessable_content)
      end

      it "prevents a second simultaneous active approval" do
        post create_path, params: approval_params
        expect { post create_path, params: approval_params }.not_to change(NonCrownOrganisationApproval, :count)
        expect(response).to have_http_status(:conflict)
      end

      it "refuses technical revocation without an institutional decision" do
        post create_path, params: approval_params
        approval = organisation.reload.active_non_crown_approval
        patch revoke_non_crown_organisation_approval_path(approval), params: { revocation_reason: "QA lacks authority" }
        expect(response).to redirect_to(organisation_path(organisation))
        expect(approval.reload.revoked_at).to be_nil
      end

      it "revokes with an authorised institutional decision and preserves the approval" do
        post create_path, params: approval_params
        approval = organisation.reload.active_non_crown_approval
        patch revoke_non_crown_organisation_approval_path(approval), params: revocation_params
        expect(response).to redirect_to(organisation_path(organisation))
        expect(approval.reload.revoked_at).to be_present
        expect(approval.revocation_authority_reference).to eq("QA-REVOCATION-20261208")
        expect(organisation.reload.active_non_crown_approval).to be_nil
      end

      it "supports a new approval after revocation without altering the former decision" do
        post create_path, params: approval_params
        first = organisation.reload.active_non_crown_approval
        patch revoke_non_crown_organisation_approval_path(first), params: revocation_params
        expect {
          post create_path, params: { non_crown_organisation_approval: approval_params[:non_crown_organisation_approval].merge(authority_reference: "QA-INSTITUTIONAL-APPROVAL-SECOND") }
        }.to change(NonCrownOrganisationApproval, :count).by(1)
        expect(organisation.reload.active_non_crown_approval.id).not_to eq(first.id)
        expect(first.reload).to be_persisted
      end

      it "handles a nonexistent approval reference without a server error" do
        patch revoke_non_crown_organisation_approval_path(id: 9_999_999), params: revocation_params
        expect(response).to have_http_status(:not_found)
      end
    end
  end
end
