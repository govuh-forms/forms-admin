# A record of an institutional decision to allow non-Crown use of GOV.UH Forms.
# A technical administrator records the authorisation; the technical role does
# not confer authority to make that decision.
class NonCrownOrganisationApproval < ApplicationRecord
  has_paper_trail
  attr_accessor :authority_confirmed

  belongs_to :organisation
  belongs_to :recorded_by, class_name: "User"
  belongs_to :revoked_by, class_name: "User", optional: true

  attr_readonly :organisation_id, :recorded_by_id, :authority_reference,
    :authorising_officer_name, :authority_scope, :approved_on

  validates :authority_reference, presence: true, length: { minimum: 6, maximum: 500 }
  validates :authorising_officer_name, presence: true, length: { maximum: 180 }
  validates :authority_scope, presence: true, length: { minimum: 15, maximum: 3000 }
  validates :approved_on, presence: true
  validates :authority_confirmed, inclusion: { in: ["1", 1, true] }, on: :create
  validate :valid_approval_date, on: :create
  validate :eligible_recording, on: :create

  scope :unrevoked, -> { where(revoked_at: nil) }

  def active?
    revoked_at.nil? && approved_on.present? && approved_on <= Date.current &&
      organisation.present? && !organisation.closed?
  end

  def revoke!(actor:, reason:, authority_reference:, authorising_officer_name:, decided_on:)
    raise ArgumentError, "Recording official is not authorised" unless
      actor&.super_admin? && actor.has_access? && !actor.disabled?
    raise ArgumentError, "Revocation requires a recorded reason" if reason.to_s.strip.empty?
    raise ArgumentError, "A verified institutional decision reference is required" if authority_reference.to_s.strip.length < 6
    raise ArgumentError, "An authorising officer must be identified" if authorising_officer_name.to_s.strip.empty?

    decision_date = Date.iso8601(decided_on.to_s)
    if decision_date > Date.current || decision_date < approved_on
      raise ArgumentError, "Revocation decision date is invalid"
    end

    archived_form_ids = []
    with_lock do
      raise ActiveRecord::RecordInvalid, self if revoked_at.present?

      # Archive every live document under the same database transaction.
      # If even one archive fails, the approval remains active.
      forms = organisation.group_forms.includes(:form).map(&:form).compact.uniq(&:id)
      forms.each do |form|
        form.with_lock do
          next unless form.has_live_version

          form.archive_live_form!
          archived_form_ids << form.id
        end
      end

      update!(revoked_at: Time.current, revoked_by: actor,
              revocation_reason: reason.to_s.strip,
              revocation_authority_reference: authority_reference.to_s.strip,
              revocation_authorising_officer_name: authorising_officer_name.to_s.strip,
              revocation_decided_on: decision_date)
    end
    archived_form_ids
  end

private

  def valid_approval_date
    errors.add(:approved_on, "must not be in the future") if approved_on && approved_on > Date.current
  end

  def eligible_recording
    unless recorded_by&.super_admin? && recorded_by.has_access? &&
        !recorded_by.disabled? && organisation && organisation.non_crown_body? && !organisation.closed? &&
        organisation.slug != "government-digital-service"
      errors.add(:base, "An authorised platform administrator must record an existing institutional decision")
    end
  end
end
