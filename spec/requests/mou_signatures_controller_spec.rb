require "rails_helper"

RSpec.describe MouSignaturesController, type: :request do
  let!(:organisation) { create(:organisation, slug: "qa-agreement-organisation") }
  let!(:recording_admin) { create(:user, organisation:, role: :super_admin, has_access: true) }
  let!(:signatory) { create(:user, organisation:, role: :organisation_admin, has_access: true) }
  let(:acceptance_params) do
    {
      mou_signature: {
        agreed: "1",
        authority_confirmed: "1",
        signatory_capacity: "QA authorised organisation administrator",
      },
    }
  end

  before { login_as(signatory) }

  def classify_organisation!(status)
    OrganisationClassification.create!(
      organisation:,
      recorded_by: recording_admin,
      status:,
      authority_reference: "QA-STATUS-#{organisation.id}",
      authorising_officer_name: "QA institutional verifier",
      effective_on: Date.current,
      evidence_checked: "1",
    )
  end

  def approve_non_crown!
    NonCrownOrganisationApproval.create!(
      organisation:,
      recorded_by: recording_admin,
      authority_reference: "QA-APPROVAL-#{organisation.id}-#{SecureRandom.hex(4)}",
      authorising_officer_name: "QA institutional officer",
      authority_scope: "QA permission to test non-Crown agreement acceptance",
      approved_on: Date.current,
      authority_confirmed: "1",
    )
  end

  context "when Crown status is unverified" do
    it "shows the verified-status requirement rather than a memorandum" do
      get mou_signature_url
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Crown organisation status not verified")
    end

    it "does not accept an unsigned or unclassified Crown memorandum" do
      expect { post mou_signature_url, params: acceptance_params }.not_to change(MouSignature, :count)
      expect(response).to have_http_status(:forbidden)
    end
  end

  context "when the organisation has verified Crown status" do
    before { classify_organisation!(:crown) }

    it "redirects the first show to the acceptance page" do
      get mou_signature_url
      expect(response).to redirect_to(new_mou_signature_url)
    end

    it "renders the memorandum for an authorised organisation administrator" do
      get new_mou_signature_url
      expect(response).to have_http_status(:ok)
      expect(assigns(:agreement_type)).to eq(:crown)
    end

    it "does not show a confirmation before acceptance" do
      get confirmation_mou_signature_url
      expect(response).to redirect_to(new_mou_signature_url)
    end

    it "records current Crown acceptance with the signed edition and signatory" do
      expect { post mou_signature_url, params: acceptance_params }.to change(MouSignature, :count).by(1)
      expect(response).to redirect_to(confirmation_mou_signature_url)

      record = organisation.mou_signatures.crown.last
      expect(record.user).to eq(signatory)
      expect(record.accepted_document_version).to eq(MouSignature::CURRENT_CROWN_EDITION)
      expect(record.document_sha256).to eq(MouSignature.current_crown_document_sha256)
    end

    it "rejects an incomplete consent or authority declaration" do
      expect { post mou_signature_url, params: { mou_signature: { agreed: "1" } } }.not_to change(MouSignature, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    context "with the current Crown memorandum already accepted" do
      before { post mou_signature_url, params: acceptance_params }

      it "displays the existing agreement" do
        get mou_signature_url
        expect(response).to have_http_status(:ok)
      end

      it "does not offer another acceptance of the same edition" do
        get new_mou_signature_url
        expect(response).to redirect_to(mou_signature_url)
      end

      it "shows the signatory's confirmation" do
        get confirmation_mou_signature_url
        expect(response).to have_http_status(:ok)
      end

      it "preserves one agreement when acceptance is submitted twice" do
        expect { post mou_signature_url, params: acceptance_params }.not_to change(MouSignature, :count)
        expect(response).to redirect_to(mou_signature_url)
      end
    end
  end

  context "when an organisation is verified as non-Crown" do
    before { classify_organisation!(:non_crown) }

    it "does not offer the Crown memorandum" do
      get mou_signature_url
      expect(response.body).to include("Crown organisation status not verified")
    end

    it "shows the participation requirement before approval" do
      get non_crown_agreement_signature_url
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Non-Crown organisation approval required")
    end

    it "rejects non-Crown signature without a recorded approval" do
      expect { post non_crown_agreement_signature_url, params: acceptance_params }.not_to change(MouSignature, :count)
      expect(response).to have_http_status(:forbidden)
    end

    context "after participation is approved" do
      let!(:approval) { approve_non_crown! }

      it "redirects the first agreement view to new acceptance" do
        get non_crown_agreement_signature_url
        expect(response).to redirect_to(new_non_crown_agreement_signature_url)
      end

      it "renders the non-Crown agreement for an authorised signatory" do
        get new_non_crown_agreement_signature_url
        expect(response).to have_http_status(:ok)
      end

      it "records acceptance against the precise approval period" do
        expect { post non_crown_agreement_signature_url, params: acceptance_params }.to change(MouSignature, :count).by(1)
        expect(response).to redirect_to(confirmation_non_crown_agreement_signature_url)
        record = organisation.mou_signatures.non_crown.last
        expect(record.user).to eq(signatory)
        expect(record.non_crown_organisation_approval).to eq(approval)
      end

      it "rejects an incomplete agreement declaration" do
        expect { post non_crown_agreement_signature_url, params: { mou_signature: { agreed: "1" } } }.not_to change(MouSignature, :count)
        expect(response).to have_http_status(:unprocessable_content)
      end

      it "does not let an ordinary organisation user accept the agreement" do
        logout
        login_as(create(:user, organisation:, role: :standard))
        expect { post non_crown_agreement_signature_url, params: acceptance_params }.not_to change(MouSignature, :count)
        expect(response).to have_http_status(:forbidden)
      end

      context "after the non-Crown agreement is accepted" do
        before { post non_crown_agreement_signature_url, params: acceptance_params }

        it "shows the accepted agreement" do
          get non_crown_agreement_signature_url
          expect(response).to have_http_status(:ok)
        end

        it "preserves the current signature when submitted again" do
          expect { post non_crown_agreement_signature_url, params: acceptance_params }.not_to change(MouSignature, :count)
          expect(response).to redirect_to(non_crown_agreement_signature_url)
        end

        it "does not accept another signature after the approval is revoked" do
          approval.revoke!(
            actor: recording_admin,
            reason: "QA institutional withdrawal",
            authority_reference: "QA-REVOCATION-#{organisation.id}",
            authorising_officer_name: "QA institutional verifier",
            decided_on: Date.current.iso8601,
          )
          expect { post non_crown_agreement_signature_url, params: acceptance_params }.not_to change(MouSignature, :count)
          expect(response).to have_http_status(:forbidden)
          expect(organisation.mou_signatures.non_crown.count).to eq(1)
        end
      end
    end
  end
end
