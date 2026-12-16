require "rails_helper"

RSpec.describe SupportEnquiry, type: :model do
  let(:complete_request) do
    {
      "category" => "using_forms",
      "name" => "Fictional requester",
      "email" => "requester@example.invalid",
      "message" => "I need help using a GOV.UH form"
    }
  end

  describe ".create_from_form!" do
    it "persists an accepted enquiry and gives the requester a separate private token" do
      record, token = nil
      expect {
        record, token = described_class.create_from_form!(complete_request)
      }.to change(described_class, :count).by(1)

      expect(record.reference).to start_with("UH-FORMS-")
      expect(token).not_to eq(record.access_token_digest)
      expect(described_class.find_by_access_token(token)).to eq(record)
    end

    %w[category name message].each do |required_field|
      it "rejects a request without #{required_field}, without creating a case" do
        expect {
          described_class.create_from_form!(complete_request.except(required_field))
        }.to raise_error(ActiveRecord::RecordInvalid)

        expect(described_class.where(contact_email: complete_request["email"])).to be_empty
      end
    end

    it "accepts a Discord contact instead of an email address" do
      attributes = complete_request.except("email").merge("discord_contact" => "fictional-requester")
      record, token = described_class.create_from_form!(attributes)

      expect(record.contact_email).to be_nil
      expect(record.discord_contact).to eq("fictional-requester")
      expect(described_class.find_by_access_token(token)).to eq(record)
    end

    it "rejects an enquiry with neither of the authorised contact methods" do
      expect {
        described_class.create_from_form!(complete_request.except("email"))
      }.to raise_error(ActiveRecord::RecordInvalid)
    end

    it "rejects an unsupported enquiry category" do
      expect {
        described_class.create_from_form!(complete_request.merge("category" => "ministerial_appointment"))
      }.to raise_error(ActiveRecord::RecordInvalid)
    end
  end
end
