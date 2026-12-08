require "rails_helper"

describe MakeFormLiveService do
  subject(:make_form_live_service) { described_class.call(current_form:, current_user:) }

  let(:organisation) { create(:organisation) }
  let(:recording_admin) { create(:user, organisation:, role: :super_admin) }
  let(:current_user) { create(:user, organisation:, role: :organisation_admin) }
  let(:group) { create(:group, organisation:, creator: current_user) }
  let(:current_form) { create(:form, :ready_for_live, :with_group, group:) }
  let(:live_form_document) { current_form.latest_form_document }

  before do
    # Publishing requires a verified Crown body and a currently accepted MOU.
    OrganisationClassification.create!(
      organisation:,
      recorded_by: recording_admin,
      status: :crown,
      authority_reference: "QA-PUBLICATION-STATUS-20261208",
      authorising_officer_name: "QA institutional verifier",
      effective_on: Date.current,
      evidence_checked: "1",
    )
    MouSignature.create!(
      user: current_user,
      organisation:,
      agreement_type: :crown,
      agreed: "1",
      authority_confirmed: true,
      signatory_capacity: "QA organisation administrator",
      accepted_document_version: MouSignature::CURRENT_CROWN_EDITION,
      document_sha256: MouSignature.current_crown_document_sha256,
    )
    current_form.set_task_status_service(TaskStatusService.new(form: current_form))
  end

  describe "#make_live" do
    it "makes the form live" do
      expect {
        make_form_live_service.make_live
      }.to change(current_form, :state).to("live")
    end

    it "does not call the SubmissionEmailMailer" do
      expect(SubmissionEmailMailer).not_to receive(:alert_email_change)
      make_form_live_service.make_live
    end

    context "when draft form has live version" do
      let(:current_form) { create :form, :live_with_draft, :with_group, group: }

      context "when submission email has not been changed" do
        it "does not call the SubmissionEmailMailer" do
          expect(SubmissionEmailMailer).not_to receive(:alert_email_change)

          make_form_live_service.make_live
        end
      end

      context "when submission email has changed" do
        before do
          current_form.submission_email = "i-have-changed@example.com"
          current_form.name = "a different name"
        end

        it "calls the SubmissionEmailMailer" do
          expect(SubmissionEmailMailer).to receive(:alert_email_change).with(
            live_email: live_form_document.content["submission_email"],
            form_name: live_form_document.content["name"],
            creator_name: current_user.name,
            creator_email: current_user.email,
          ).and_return(double("delivery", deliver_now: true))

          make_form_live_service.make_live
        end
      end
    end
  end

  describe "#make_language_live" do
    subject(:make_form_live_service) { described_class.call(current_form:, current_user:, language:) }

    context "when the language being made live is English" do
      let(:language) { "en" }

      context "when the form is a draft" do
        it "makes the English form live" do
          expect {
            make_form_live_service.make_language_live
          }.to change(current_form, :state).to("live_with_draft")
          .and change(FormDocument.where(form: current_form, tag: "live", language: "en"), :count).by(1)
          .and not_change(FormDocument.where(form: current_form, tag: "live", language: "cy"), :count)
        end

        it "does not call the SubmissionEmailMailer" do
          expect(SubmissionEmailMailer).not_to receive(:alert_email_change)
          make_form_live_service.make_language_live
        end
      end
    end

    context "when the language being made live is Welsh" do
      let(:language) { "cy" }

      context "when the form has a live English version" do
        let(:current_form) { create :form, :ready_for_live, :with_welsh_translation, :with_group, group: }

        before do
          current_form.make_english_version_live!
        end

        it "makes the Welsh form live" do
          expect {
            make_form_live_service.make_language_live
          }.to change(FormDocument.where(form: current_form, tag: "live", language: "cy"), :count).by(1)
          .and change(FormDocument.where(form: current_form, tag: "live", language: "en"), :count).by(1)
        end

        it "does not call the SubmissionEmailMailer" do
          expect(SubmissionEmailMailer).not_to receive(:alert_email_change)
          make_form_live_service.make_language_live
        end
      end
    end
  end

  describe "#page_title" do
    before do
      make_form_live_service.make_live
    end

    it "returns a page title" do
      expect(make_form_live_service.page_title).to eq I18n.t("page_titles.your_form_is_live")
    end

    context "when changes to live form are being made live" do
      let(:current_form) { create :form, :live_with_draft, :with_group, group: }

      it "returns a different page title" do
        expect(make_form_live_service.page_title).to eq I18n.t("page_titles.your_changes_are_live")
      end
    end
  end

  describe "#confirmation_page_body" do
    before do
      make_form_live_service.make_live
    end

    it "returns a confirmation page body" do
      expect(make_form_live_service.confirmation_page_body).to eq I18n.t("make_live.confirmation.body_html")
    end

    context "when changes to live form are being made live" do
      let(:current_form) { create :form, :live_with_draft, :with_group, group: }

      it "returns different confirmation page body" do
        expect(make_form_live_service.confirmation_page_body).to eq I18n.t("make_changes_live.confirmation.body_html")
      end
    end
  end
end
