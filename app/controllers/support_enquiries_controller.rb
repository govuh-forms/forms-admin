class SupportEnquiriesController < WebController
  before_action :ensure_authorised_staff
  before_action :load_ticket, only: %i[show update]

  def params_to_log
    {}
  end

  def index
    @enquiries = SupportEnquiry.order(created_at: :desc).limit(150)
  end

  def show; end

  def update
    allowed = params.require(:support_enquiry).permit(:status, :staff_reply)
    unless SupportEnquiry::STATUSES.include?(allowed[:status].to_s)
      return render plain: "Invalid ticket status", status: :unprocessable_entity
    end
    @enquiry.assign_attributes(allowed)
    if @enquiry.will_save_change_to_staff_reply?
      @enquiry.replied_at = @enquiry.staff_reply.present? ? Time.current : nil
    end
    @enquiry.handled_by = @current_user.email
    if @enquiry.save
      redirect_to support_enquiry_path(@enquiry), notice: "Support enquiry updated."
    else
      render :show, status: :unprocessable_entity
    end
  end

  private

  def load_ticket
    @enquiry = SupportEnquiry.find(params[:id])
  end

  def ensure_authorised_staff
    head :forbidden unless @current_user&.has_access? && @current_user.super_admin? && !acting_as?
  end
end
