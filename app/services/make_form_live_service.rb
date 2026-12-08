class MakeFormLiveService
  class << self
    def call(**args)
      new(**args)
    end
  end

  def initialize(current_form:, current_user:, language: nil)
    @current_form = current_form
    @current_form_was_live = current_form.is_live?
    @current_form_was_archived = current_form.is_archived?
    @current_live_or_archived_form = FormDocument::Content.from_form_document(current_form.latest_form_document) if current_form.is_live?
    @current_user = current_user
    @language = language
  end

  def make_live
    with_organisation_publication_authorisation { @current_form.make_live! }

    if live_form_submission_email_has_changed
      SubmissionEmailMailer.alert_email_change(
        live_email: @current_live_or_archived_form.submission_email,
        form_name: @current_live_or_archived_form.name,
        creator_name: @current_user.name,
        creator_email: @current_user.email,
      ).deliver_now
    end
  end

  def make_language_live
    with_organisation_publication_authorisation do
      if @language == "en"
        make_english_live
      else
        make_welsh_live
      end
    end
  end

  def page_title
    return I18n.t("page_titles.your_form_is_live") if @current_form_was_archived
    return I18n.t("page_titles.your_welsh_form_is_live") if @current_form_was_live && @language == "cy"
    return I18n.t("page_titles.your_changes_are_live") if @current_form_was_live
    return I18n.t("page_titles.your_english_form_is_live") if @language == "en"

    I18n.t("page_titles.your_form_is_live")
  end

  def confirmation_page_body
    return I18n.t("make_changes_live.confirmation.body_html_cy").html_safe if @current_form_was_live && @current_form.has_welsh_translation?
    return I18n.t("make_changes_live.confirmation.body_html").html_safe if @current_form_was_live

    return I18n.t("make_live.confirmation.body_individual_language_html").html_safe if @language.present?
    return I18n.t("make_live.confirmation.body_html_cy").html_safe if @current_form.has_welsh_translation?

    I18n.t("make_live.confirmation.body_html").html_safe
  end

private

  # Hold the same approval lock used by revocation throughout publication.
  # A form cannot become live after its approval has been revoked.
  def with_organisation_publication_authorisation
    organisation = @current_form.group&.organisation
    raise ActiveRecord::RecordNotSaved, "Organisation classification required" unless organisation

    if organisation.crown_body?
      unless organisation.authorised_to_publish_forms?
        raise ActiveRecord::RecordNotSaved, "Current Crown memorandum required"
      end

      return yield
    end

    unless organisation.non_crown_body?
      raise ActiveRecord::RecordNotSaved, "Verified organisation classification required"
    end

    approval = organisation.active_non_crown_approval
    unless approval
      raise ActiveRecord::RecordNotSaved, "Current non-Crown participation approval required"
    end

    approval.with_lock do
      unless approval.active? && organisation.current_non_crown_agreement?
        raise ActiveRecord::RecordNotSaved, "Current non-Crown agreement required"
      end

      yield
    end
  end

  def make_english_live
    @current_form.make_english_version_live!
  end

  def make_welsh_live
    @current_form.make_welsh_version_live!
  end

  def live_form_submission_email_has_changed
    @current_form_was_live && @current_live_or_archived_form.submission_email != @current_form.submission_email
  end
end
