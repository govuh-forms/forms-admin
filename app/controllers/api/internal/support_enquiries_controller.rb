module Api
  module Internal
    class SupportEnquiriesController < ApplicationController
      skip_forgery_protection
      before_action :verify_signed_request
      before_action :set_private_response_headers

      def create
        data = params.require(:support_enquiry).permit(:name, :email, :discord_contact, :message, :category).to_h
        ticket, token = SupportEnquiry.create_from_form!(data)
        render json: { reference: ticket.reference, access_token: token }, status: :created
      rescue ActiveRecord::RecordInvalid => error
        render json: { error: "The request could not be accepted", details: error.record.errors.full_messages }, status: :unprocessable_entity
      end

      def status
        ticket = SupportEnquiry.find_by_access_token(params[:access_token])
        return head :not_found unless ticket
        render json: {
          reference: ticket.reference, status: ticket.status,
          reply: ticket.staff_reply, replied_at: ticket.replied_at
        }, status: :ok
      end

      private

      def set_private_response_headers
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Robots-Tag"] = "noindex, nofollow"
      end

      def verify_signed_request
        secret = ENV["FORMS_SUPPORT_API_SECRET"]
        timestamp = request.headers["X-UH-Support-Timestamp"].to_s
        signature = request.headers["X-UH-Support-Signature"].to_s
        valid_time = timestamp.match?(/\A\d{10}\z/) && (Time.now.to_i - timestamp.to_i).abs <= 180
        return head :unauthorized unless secret.present? && valid_time && signature.match?(/\A[0-9a-f]{64}\z/)
        expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{request.raw_post}")
        return head :unauthorized unless ActiveSupport::SecurityUtils.secure_compare(expected, signature)
      end
    end
  end
end
