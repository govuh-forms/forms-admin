class SupportEnquiry < ApplicationRecord
  has_paper_trail

  STATUSES = %w[open in_progress answered closed].freeze
  CATEGORIES = %w[using_forms about_forms].freeze

  validates :reference, :access_token_digest, presence: true, uniqueness: true
  validates :category, inclusion: { in: CATEGORIES }
  validates :status, inclusion: { in: STATUSES }
  validates :contact_name, presence: true, length: { maximum: 150 }
  validates :contact_email, length: { maximum: 254 },
                            format: { with: URI::MailTo::EMAIL_REGEXP }, allow_blank: true
  validates :discord_contact, length: { maximum: 100 },
                              format: { with: /\A[^\x00-\x1F\x7F]+\z/ }, allow_blank: true
  validate :contact_detail_present

  def contact_detail_present
    errors.add(:base, "Provide an email address or Discord username or user ID") if contact_email.blank? && discord_contact.blank?
  end
  validates :message, presence: true, length: { maximum: 10000 }
  validates :staff_reply, length: { maximum: 10000 }
  validates :staff_reply, presence: true, if: -> { status == "answered" }

  def self.create_from_form!(attributes)
    token = SecureRandom.urlsafe_base64(32)
    enquiry = create!(
      reference: "UH-FORMS-#{SecureRandom.hex(6).upcase}",
      category: attributes["category"],
      contact_name: attributes["name"],
      contact_email: attributes["email"].presence,
      discord_contact: attributes["discord_contact"].presence,
      message: attributes["message"],
      access_token_digest: Digest::SHA256.hexdigest(token)
    )
    [enquiry, token]
  end

  def self.find_by_access_token(token)
    return nil unless token.is_a?(String) && token.match?(/\A[A-Za-z0-9_-]{35,60}\z/)
    find_by(access_token_digest: Digest::SHA256.hexdigest(token))
  end
end
