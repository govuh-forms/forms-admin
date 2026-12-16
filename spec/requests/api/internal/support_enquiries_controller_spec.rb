require "rails_helper"
require "openssl"

RSpec.describe "GOV.UH Forms first-party support intake", type: :request do
  let(:secret) { "isolated-qa-support-hmac-secret" }
  let(:timestamp) { Time.current.to_i.to_s }
  let(:valid_enquiry) do
    {
      "category" => "using_forms",
      "name" => "Fictional requester",
      "email" => "requester@example.invalid",
      "message" => "Help with an existing GOV.UH form"
    }
  end

  around do |example|
    previous = ENV["FORMS_SUPPORT_API_SECRET"]
    ENV["FORMS_SUPPORT_API_SECRET"] = secret
    example.run
  ensure
    ENV["FORMS_SUPPORT_API_SECRET"] = previous
  end

  def signed_headers(body)
    {
      "CONTENT_TYPE" => "application/json",
      "X-UH-Support-Timestamp" => timestamp,
      "X-UH-Support-Signature" => OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{body}")
    }
  end

  def post_enquiry(enquiry, headers_override: nil)
    body = { support_enquiry: enquiry }.to_json
    post "/api/internal/support_enquiries", params: body,
      headers: headers_override || signed_headers(body)
  end

  it "creates one protected record, returning only a reference and private access token" do
    expect { post_enquiry(valid_enquiry) }.to change(SupportEnquiry, :count).by(1)

    expect(response).to have_http_status(:created)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(response.parsed_body).to include("reference", "access_token")
    expect(response.parsed_body).not_to have_key("message")
    expect(SupportEnquiry.find_by_access_token(response.parsed_body.fetch("access_token")))
      .to eq(SupportEnquiry.last)
  end

  %w[name message category].each do |field|
    it "returns a controlled validation error for a missing #{field} without saving a case" do
      expect {
        post_enquiry(valid_enquiry.except(field))
      }.not_to change(SupportEnquiry, :count)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body.fetch("error")).to eq("The request could not be accepted")
    end
  end

  it "refuses a signed body if its message is modified after signing" do
    original_body = { support_enquiry: valid_enquiry }.to_json
    modified = valid_enquiry.merge("message" => "This was not the signed message")

    expect {
      post_enquiry(modified, headers_override: signed_headers(original_body))
    }.not_to change(SupportEnquiry, :count)

    expect(response).to have_http_status(:forbidden)
    expect(response).not_to be_redirect
    expect(response.headers["Cache-Control"]).to eq("no-store")
  end

  it "refuses an unsigned public request without creating a support case" do
    body = { support_enquiry: valid_enquiry }.to_json

    expect {
      post "/api/internal/support_enquiries", params: body,
        headers: { "CONTENT_TYPE" => "application/json" }
    }.not_to change(SupportEnquiry, :count)

    expect(response).to have_http_status(:forbidden)
    expect(response).not_to be_redirect
    expect(response.headers["Cache-Control"]).to eq("no-store")
  end

  it "refuses an otherwise correctly signed request outside the allowed time window" do
    body = { support_enquiry: valid_enquiry }.to_json
    expired = (Time.current.to_i - 3600).to_s
    headers = {
      "CONTENT_TYPE" => "application/json",
      "X-UH-Support-Timestamp" => expired,
      "X-UH-Support-Signature" => OpenSSL::HMAC.hexdigest("SHA256", secret, "#{expired}.#{body}")
    }

    expect {
      post "/api/internal/support_enquiries", params: body, headers:
    }.not_to change(SupportEnquiry, :count)

    expect(response).to have_http_status(:forbidden)
    expect(response).not_to be_redirect
  end

  it "requires both the signed internal request and the correct private case token for status" do
    post_enquiry(valid_enquiry)
    token = response.parsed_body.fetch("access_token")

    get "/api/internal/support_enquiries/status/#{token}", headers: signed_headers("")
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.fetch("status")).to eq("open")

    get "/api/internal/support_enquiries/status/#{"a" * 43}", headers: signed_headers("")
    expect(response).to have_http_status(:not_found)
  end
end
