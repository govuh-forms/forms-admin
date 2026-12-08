class Organisation < ApplicationRecord
  has_paper_trail

  has_many :groups
  has_many :group_forms, through: :groups
  has_many :users

  has_many :mou_signatures
  has_many :non_crown_organisation_approvals
  has_one :organisation_classification
  has_one :active_non_crown_approval, -> { where(revoked_at: nil) },
    class_name: "NonCrownOrganisationApproval"

  # Classifications come from documented institutional evidence, not
  # technical account permissions or historic Forms agreement records.
  def crown_body?
    organisation_classification&.crown? == true
  end

  def non_crown_body?
    organisation_classification&.non_crown? == true
  end

  def non_crown_participant?
    non_crown_body? || non_crown_organisation_approvals.exists?
  end

  def current_crown_agreement?
    crown_body? &&
      mou_signatures.crown.where(
        accepted_document_version: MouSignature::CURRENT_CROWN_EDITION
      ).exists?
  end

  def authorised_to_publish_forms?
    return false if closed?

    if crown_body?
      slug == "government-digital-service" || current_crown_agreement?
    elsif non_crown_body?
      current_non_crown_agreement?
    else
      false
    end
  end

  def current_non_crown_agreement?
    approval = active_non_crown_approval
    return false unless non_crown_body? && approval&.active?

    mou_signatures.non_crown.where(
      accepted_document_version: MouSignature::CURRENT_NON_CROWN_EDITION,
      non_crown_organisation_approval_id: approval.id
    ).exists?
  end
  has_many :organisation_domains, dependent: :destroy

  has_many :organisation_brands, dependent: :destroy
  has_many :brands, -> { order(:name) }, through: :organisation_brands

  belongs_to :default_brand, class_name: "Brand", optional: true

  validate :default_brand_is_available, if: :default_brand_id_changed?

  scope :not_closed, -> { where(closed: false) }
  scope :with_users, -> { joins(:users).distinct.order(:name) }

  scope :by_name, lambda { |name|
    if name.present?
      where(
        "lower(name) LIKE :search OR lower(abbreviation) LIKE :search OR EXISTS (
          SELECT 1 FROM organisation_domains
          WHERE organisation_domains.organisation_id = organisations.id
            AND organisation_domains.domain LIKE :search
        )",
        search: "%#{sanitize_sql_like(name.downcase)}%",
      )
    end
  }

  scope :by_agreement_type, lambda { |agreement_type|
    current_crown = MouSignature.crown.where(
      accepted_document_version: MouSignature::CURRENT_CROWN_EDITION,
    ).where.not(organisation_id: nil)
    current_non_crown = MouSignature.non_crown.where(
      accepted_document_version: MouSignature::CURRENT_NON_CROWN_EDITION,
    ).where.not(organisation_id: nil)
    current_agreements = current_crown.or(current_non_crown)

    case agreement_type
    when "crown"
      where(id: current_crown.select(:organisation_id))
    when "non_crown"
      where(id: current_non_crown.select(:organisation_id))
    when "signed"
      where(id: current_agreements.select(:organisation_id))
    when "none"
      where.not(id: current_agreements.select(:organisation_id))
    end
  }

  scope :for_domain, lambda { |domain|
    joins(:organisation_domains)
      .where(organisation_domains: { domain: domain })
  }

  scope :order_by_user_count, lambda {
    order(Arel.sql("(SELECT COUNT(*) FROM users WHERE users.organisation_id = organisations.id) DESC"))
      .order(:name)
  }

  scope :order_by_live_form_count, lambda {
    order(Arel.sql("(SELECT COUNT(*) FROM groups_form_ids INNER JOIN groups ON groups.id = groups_form_ids.group_id INNER JOIN forms ON forms.id = groups_form_ids.form_id WHERE groups.organisation_id = organisations.id AND forms.state IN ('live', 'live_with_draft')) DESC"))
      .order(:name)
  }

  scope :order_by_draft_form_count, lambda {
    order(Arel.sql("(SELECT COUNT(*) FROM groups_form_ids INNER JOIN groups ON groups.id = groups_form_ids.group_id INNER JOIN forms ON forms.id = groups_form_ids.form_id WHERE groups.organisation_id = organisations.id AND forms.state = 'draft') DESC"))
      .order(:name)
  }

  scope :order_by_first_agreement_date, lambda {
    order(Arel.sql("(SELECT MIN(created_at) FROM mou_signatures WHERE mou_signatures.organisation_id = organisations.id) DESC NULLS LAST"))
      .order(:name)
  }

  def name_with_abbreviation
    if abbreviation.present? && abbreviation != name
      "#{name} (#{abbreviation})"
    else
      name
    end
  end

  def admin_users
    users.organisation_admin.where(has_access: true)
  end

  alias_method :organisation_admin_users, :admin_users

  def as_json(options = {})
    options[:only] ||= %i[id name]
    options[:methods] ||= %i[organisation_admin_users]
    super(options)
  end

private

  def default_brand_is_available
    return if default_brand_id.nil?
    return if organisation_brands.exists?(brand_id: default_brand_id)

    errors.add(:default_brand, :not_available)
  end
end
