require "rails_helper"

RSpec.describe OrganisationClassificationsController, type: :request do
  let!(:organisation) { create(:organisation, slug: "qa-unclassified-organisation") }
  let(:classification_params) do
    {
      organisation_classification: {
        status: "non_crown",
        authority_reference: "QA-INSTITUTIONAL-SOURCE-20261208",
        authorising_officer_name: "QA verifying officer",
        effective_on: Date.current.iso8601,
        evidence_checked: "1",
      },
    }
  end
  let(:new_path) { new_organisation_classification_path(organisation_id: organisation.id) }
  let(:create_path) { organisation_classifications_path(organisation_id: organisation.id) }

  context "when the user is not an authorised super administrator" do
    before { login_as_standard_user }

    it "does not offer the classification form" do
      get new_path
      expect(response).to have_http_status(:forbidden)
    end

    it "does not permit classification by a standard user" do
      expect { post create_path, params: classification_params }.not_to change(OrganisationClassification, :count)
      expect(response).to have_http_status(:forbidden)
    end
  end

  context "when the user is a super administrator" do
    before { login_as_super_admin_user }

    it "renders the evidence-based classification form" do
      get new_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Record organisation status")
      expect(response.body).to include("Authority or official source reference")
    end

    it "records verified non-Crown status and its named authority" do
      expect { post create_path, params: classification_params }.to change(OrganisationClassification, :count).by(1)
      expect(response).to redirect_to(organisation_path(organisation))

      status = organisation.reload.organisation_classification
      expect(status).to be_non_crown
      expect(status.authority_reference).to eq("QA-INSTITUTIONAL-SOURCE-20261208")
      expect(status.authorising_officer_name).to eq("QA verifying officer")
      expect(status.recorded_by.super_admin?).to be(true)
    end

    it "can record verified Crown status, independently of technical role" do
      expect {
        post create_path, params: { organisation_classification: classification_params[:organisation_classification].merge(status: "crown") }
      }.to change(OrganisationClassification, :count).by(1)
      expect(organisation.reload.organisation_classification).to be_crown
    end

    it "rejects an unconfirmed source rather than inferring classification" do
      invalid = { organisation_classification: classification_params[:organisation_classification].merge(evidence_checked: "0") }
      expect { post create_path, params: invalid }.not_to change(OrganisationClassification, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects an incomplete institutional reference" do
      invalid = { organisation_classification: classification_params[:organisation_classification].merge(authority_reference: "QA") }
      expect { post create_path, params: invalid }.not_to change(OrganisationClassification, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "rejects a future institutional effective date" do
      invalid = { organisation_classification: classification_params[:organisation_classification].merge(effective_on: (Date.current + 1).iso8601) }
      expect { post create_path, params: invalid }.not_to change(OrganisationClassification, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "does not replace an existing verified classification" do
      post create_path, params: classification_params
      previous = organisation.reload.organisation_classification
      expect {
        post create_path, params: { organisation_classification: classification_params[:organisation_classification].merge(status: "crown") }
      }.not_to change(OrganisationClassification, :count)
      expect(response).to have_http_status(:conflict)
      expect(organisation.reload.organisation_classification.id).to eq(previous.id)
      expect(organisation.organisation_classification).to be_non_crown
    end

    it "redirects the recording page for an already classified organisation" do
      post create_path, params: classification_params
      get new_path
      expect(response).to redirect_to(organisation_path(organisation))
    end

    it "does not classify a closed organisation" do
      organisation.update!(closed: true)
      expect { post create_path, params: classification_params }.not_to change(OrganisationClassification, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
