require "rails_helper"

RSpec.describe NonCrownOrganisationApproval do
  subject(:approval) { described_class.allocate }

  let(:actor) do
    double("authorised recorder", super_admin?: true, has_access?: true, disabled?: false)
  end
  let(:valid_details) do
    {
      actor:,
      reason: "Institutional decision to withdraw participation",
      authority_reference: "UH-DECISION-2026-123",
      authorising_officer_name: "Authorised institutional officer",
      decided_on: Date.current.iso8601,
    }
  end

  before do
    allow(approval).to receive(:approved_on).and_return(Date.current - 2)
    allow(approval).to receive(:with_lock).and_yield
    allow(approval).to receive(:revoked_at).and_return(nil)
  end

  it "refuses to act without a decision reference" do
    expect(approval).not_to receive(:update!)
    expect {
      approval.revoke!(**valid_details.merge(authority_reference: ""))
    }.to raise_error(ArgumentError, /decision reference/)
  end

  it "refuses to act without the officer who authorised revocation" do
    expect(approval).not_to receive(:update!)
    expect {
      approval.revoke!(**valid_details.merge(authorising_officer_name: ""))
    }.to raise_error(ArgumentError, /authorising officer/)
  end

  it "refuses a decision dated after today" do
    expect(approval).not_to receive(:update!)
    expect {
      approval.revoke!(**valid_details.merge(decided_on: (Date.current + 1).iso8601))
    }.to raise_error(ArgumentError, /date is invalid/)
  end

  it "refuses to revoke before the initial participation decision" do
    expect(approval).not_to receive(:update!)
    expect {
      approval.revoke!(**valid_details.merge(decided_on: (Date.current - 3).iso8601))
    }.to raise_error(ArgumentError, /date is invalid/)
  end

  context "with an existing live form" do
    let(:form) { double("live form", id: 19, has_live_version: true) }
    let(:group_form) { double("group form", form:) }
    let(:links) { double("group form relation") }
    let(:organisation) { double("organisation", group_forms: links) }

    before do
      allow(links).to receive(:includes).with(:form).and_return([group_form])
      allow(approval).to receive(:organisation).and_return(organisation)
      allow(form).to receive(:with_lock).and_yield
    end

    it "archives the form and records the actual institutional authority" do
      expect(form).to receive(:archive_live_form!)
      expect(approval).to receive(:update!).with(
        hash_including(
          revoked_by: actor,
          revocation_authority_reference: valid_details[:authority_reference],
          revocation_authorising_officer_name: valid_details[:authorising_officer_name],
          revocation_decided_on: Date.current
        )
      )
      expect(approval.revoke!(**valid_details)).to eq([19])
    end

    it "does not update the approval if archival fails" do
      allow(form).to receive(:archive_live_form!).and_raise(ActiveRecord::RecordNotSaved)
      expect(approval).not_to receive(:update!)
      expect { approval.revoke!(**valid_details) }.to raise_error(ActiveRecord::RecordNotSaved)
    end
  end
end
