# Records the evidenced institutional status of an organisation.
# Technical Forms permissions neither create Crown status nor approve participation.
class OrganisationClassification < ApplicationRecord
  has_paper_trail
  attr_accessor :evidence_checked

  belongs_to :organisation
  belongs_to :recorded_by, class_name: "User"

  enum :status, { crown: "crown", non_crown: "non_crown" }, validate: true

  validates :organisation_id, uniqueness: true
  validates :authority_reference, presence: true, length: { minimum: 6, maximum: 500 }
  validates :authorising_officer_name, presence: true, length: { maximum: 180 }
  validates :effective_on, presence: true
  validates :evidence_checked, inclusion: { in: ["1", 1, true] }, on: :create
  validate :recording_authorised, on: :create
  validate :classification_consistent_with_existing_agreements, on: :create

  attr_readonly :organisation_id, :status, :authority_reference,
                :authorising_officer_name, :effective_on, :recorded_by_id

private

  def recording_authorised
    unless recorded_by&.super_admin? && recorded_by.has_access? &&
           !recorded_by.disabled? && organisation && !organisation.closed?
      errors.add(:base, "A currently authorised administrator must record verified institutional evidence")
    end

    if effective_on && effective_on > Date.current
      errors.add(:effective_on, "must not be in the future")
    end
  end

  def classification_consistent_with_existing_agreements
    return unless organisation

    if crown? && (organisation.non_crown_organisation_approvals.exists? || organisation.mou_signatures.non_crown.exists?)
      errors.add(:base, "This organisation has non-Crown participation or agreement history. Its status needs an authorised review before reclassification")
    elsif non_crown? && organisation.mou_signatures.crown.exists?
      errors.add(:base, "This organisation has Crown agreement history. Its status needs an authorised review before reclassification")
    end
  end
end
