require "rails_helper"

RSpec.describe "GOV.UH Forms support staff casework", type: :request do
  let!(:enquiry) do
    SupportEnquiry.create_from_form!(
      "category" => "using_forms",
      "name" => "Fictional requester",
      "email" => "requester@example.invalid",
      "message" => "I need help using a published form"
    ).first
  end

  it "rejects access to private casework from an ordinary Forms editor" do
    login_as standard_user
    get support_enquiries_path

    expect(response).to have_http_status(:forbidden)
  end

  context "with the existing authorised super-administrator staff role" do
    before { login_as_super_admin_user }

    it "shows the native inbox and selected case" do
      get support_enquiries_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(enquiry.reference)

      get support_enquiry_path(enquiry)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("I need help using a published form")
    end

    it "does not mark an enquiry answered without an actual reply" do
      patch support_enquiry_path(enquiry), params: {
        support_enquiry: { status: "answered", staff_reply: "" }
      }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("There is a problem")
      expect(enquiry.reload.status).to eq("open")
      expect(enquiry.replied_at).to be_nil
    end

    it "records a substantive staff reply and its timestamp" do
      patch support_enquiry_path(enquiry), params: {
        support_enquiry: { status: "answered", staff_reply: "Please use the existing GOV.UH Forms guidance." }
      }

      expect(response).to redirect_to(support_enquiry_path(enquiry))
      expect(enquiry.reload.status).to eq("answered")
      expect(enquiry.staff_reply).to include("existing GOV.UH Forms guidance")
      expect(enquiry.replied_at).not_to be_nil
    end

    it "clears the visible reply timestamp when staff withdraw the reply" do
      enquiry.update!(status: "answered", staff_reply: "Original QA response", replied_at: 1.hour.ago)

      patch support_enquiry_path(enquiry), params: {
        support_enquiry: { status: "in_progress", staff_reply: "" }
      }

      expect(response).to redirect_to(support_enquiry_path(enquiry))
      expect(enquiry.reload.status).to eq("in_progress")
      expect(enquiry.staff_reply).to be_blank
      expect(enquiry.replied_at).to be_nil
    end
  end
end
