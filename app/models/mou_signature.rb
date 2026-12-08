class MouSignature < ApplicationRecord
  CURRENT_CROWN_EDITION = "UH-FORMS-CROWN-MOU-2026-10-20".freeze
  CURRENT_NON_CROWN_EDITION = "UH-FORMS-NON-CROWN-AGREEMENT-2026-12-06".freeze
  attr_accessor :agreed

  belongs_to :user
  belongs_to :organisation, optional: true
  belongs_to :mou_delegation, optional: true
  belongs_to :non_crown_organisation_approval, optional: true

  enum :agreement_type, {
    crown: "crown",
    non_crown: "non_crown",
  }

  # A signature is a deliberate institutional acceptance, not an inference
  # from administrative or cross-organisation Forms group access.
  validates :agreed, inclusion: { in: ["1", 1, true], message: "You must accept the agreement" }, on: :create
  validates :authority_confirmed, acceptance: { accept: true }, on: :create
  validates :signatory_capacity, presence: true, length: { maximum: 180 }, on: :create
  validates :accepted_document_version, inclusion: { in: [CURRENT_CROWN_EDITION, CURRENT_NON_CROWN_EDITION] }, on: :create
  validate :agreement_edition_matches_type, on: :create
  validates :document_sha256, format: { with: /\A[a-f0-9]{64}\z/ }, on: :create
  validate :authorised_organisation_signatory, on: :create

  def self.current_crown_document_sha256
    Digest::SHA256.file(Rails.root.join("app/views/mou_signatures/_mou_version_current.html.erb")).hexdigest
  end

  def self.current_non_crown_document_sha256
    Digest::SHA256.file(Rails.root.join("app/views/mou_signatures/_non_crown_agreement_version_current.html.erb")).hexdigest
  end

  def self.add_mou_signature_organisation(user)
    mous_without_organisations = MouSignature.where(user:, organisation: nil)
    mous_without_organisations.update!(organisation_id: user.organisation.id)
  end

  private

  def authorised_organisation_signatory
    direct = mou_delegation.nil? &&
             user&.organisation_admin? && user.has_access? &&
             organisation_id.present? && user.organisation_id == organisation_id &&
             organisation&.slug != "government-digital-service"
    delegated = mou_delegation.present? &&
                mou_delegation.user_id == user_id &&
                mou_delegation.organisation_id == organisation_id &&
                mou_delegation.agreement_edition == accepted_document_version &&
                mou_delegation.active? &&
                user&.has_access?

    permitted = if crown?
                  non_crown_organisation_approval_id.nil? &&
                    organisation&.crown_body? && (direct || delegated)
                elsif non_crown?
                  organisation&.non_crown_body? &&
                    non_crown_organisation_approval&.active? &&
                    non_crown_organisation_approval.organisation_id == organisation_id && direct
                else
                  false
                end
    unless permitted
      errors.add(:base, "Acceptance requires a currently approved organisation and an authorised signatory")
    end
  end

  def agreement_edition_matches_type
    expected = crown? ? CURRENT_CROWN_EDITION : CURRENT_NON_CROWN_EDITION
    errors.add(:accepted_document_version, "does not match this agreement") unless accepted_document_version == expected
    expected_hash = crown? ? self.class.current_crown_document_sha256 : self.class.current_non_crown_document_sha256
    errors.add(:document_sha256, "does not match the current agreement") unless document_sha256 == expected_hash
  end
end
