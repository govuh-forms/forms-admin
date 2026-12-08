class NonCrownOrganisationApprovalsController < WebController
  before_action :require_platform_recording_access
  before_action :set_organisation, only: %i[new create]

  def new
    return head :forbidden unless @organisation.non_crown_body?

    @approval = NonCrownOrganisationApproval.new(organisation: @organisation)
    return redirect_to organisation_path(@organisation) if @organisation.active_non_crown_approval.present?
  end

  def create
    return head :forbidden unless @organisation.non_crown_body?
    return head :conflict if @organisation.active_non_crown_approval.present?

    @approval = NonCrownOrganisationApproval.new(approval_params)
    @approval.organisation = @organisation
    @approval.recorded_by = current_user
    if @approval.save
      redirect_to organisation_path(@organisation), notice: "Non-Crown authorisation recorded"
    else
      render :new, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @approval.errors.add(:base, "An unrevoked approval already exists for this organisation")
    render :new, status: :unprocessable_content
  end

  def revoke
    @approval = NonCrownOrganisationApproval.find(params[:id])
    archived_form_ids = @approval.revoke!(
      actor: current_user,
      reason: params[:revocation_reason],
      authority_reference: params[:revocation_authority_reference],
      authorising_officer_name: params[:revocation_authorising_officer_name],
      decided_on: params[:revocation_decided_on]
    )
    redirect_to organisation_path(@approval.organisation),
                notice: "Non-Crown authorisation revoked; #{archived_form_ids.size} live forms archived"
  rescue ActiveRecord::RecordNotFound
    head :not_found
  rescue ArgumentError, Date::Error, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved,
         AASM::InvalidTransition
    redirect_to organisation_path(@approval.organisation),
                alert: "Approval not revoked. Check the decision details and live-form archival status."
  end

private

  def require_platform_recording_access
    head :forbidden unless current_user&.super_admin? &&
      current_user.has_access? && !current_user.disabled? && !acting_as?
  end

  def set_organisation
    @organisation = Organisation.find(params.require(:organisation_id))
  end

  def approval_params
    params.require(:non_crown_organisation_approval).permit(
      :authority_reference, :authorising_officer_name, :authority_scope,
      :approved_on, :authority_confirmed
    )
  end
end
