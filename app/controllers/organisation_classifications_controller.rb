class OrganisationClassificationsController < WebController
  before_action :require_recording_access
  before_action :set_organisation

  def new
    return redirect_to organisation_path(@organisation) if @organisation.organisation_classification.present?

    @classification = OrganisationClassification.new(organisation: @organisation)
  end

  def create
    return head :conflict if @organisation.organisation_classification.present?

    @classification = OrganisationClassification.new(classification_params)
    @classification.organisation = @organisation
    @classification.recorded_by = current_user

    if @classification.save
      redirect_to organisation_path(@organisation), notice: "Verified organisation classification recorded"
    else
      render :new, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @classification.errors.add(:base, "A classification already exists for this organisation")
    render :new, status: :unprocessable_content
  end

private

  def require_recording_access
    head :forbidden unless current_user&.super_admin? &&
      current_user.has_access? && !current_user.disabled? && !acting_as?
  end

  def set_organisation
    @organisation = Organisation.find(params.require(:organisation_id))
  end

  def classification_params
    params.require(:organisation_classification).permit(
      :status, :authority_reference, :authorising_officer_name,
      :effective_on, :evidence_checked
    )
  end
end
