class GroupPolicy < ApplicationPolicy
  def new?
    non_crown_access_allowed?
  end
  alias_method :create?, :new?

  def show?
    return true if user.super_admin?
    non_crown_access_allowed? && (organisation_admin_or_super_admin? || user.groups.include?(record))
  end

  def edit?
    return true if user.super_admin?
    non_crown_access_allowed? && (organisation_admin_or_super_admin? || group_admin?)
  end

  alias_method :update?, :edit?
  alias_method :add_editor?, :edit?

  def move?
    user.super_admin? && non_crown_access_allowed?
  end

  def manage_feature_flags?
    user.super_admin?
  end

  def delete?
    user.super_admin? || (non_crown_access_allowed? && organisation_admin_or_super_admin?)
  end

  alias_method :destroy?, :delete?

  def upgrade?
    return false unless organisation_admin_or_super_admin?
    return true unless Settings.features.organisation_agreement.enabled
    return true if record.organisation.slug == "government-digital-service"

    return record.organisation.current_non_crown_agreement? if record.organisation.non_crown_participant?

    record.organisation.mou_signatures.where(
      agreement_type: :crown,
      accepted_document_version: MouSignature::CURRENT_CROWN_EDITION,
    ).exists?
  end

  def add_group_admin?
    user.super_admin? || (non_crown_access_allowed? && organisation_admin_or_super_admin?)
  end

  def request_upgrade?
    non_crown_access_allowed? && group_admin? && !record.active? && record.organisation.admin_users.present?
  end

  def review_upgrade?
    upgrade? && record.upgrade_requested?
  end

private

  def non_crown_access_allowed?
    org = record.respond_to?(:organisation) ? record.organisation : nil
    !org&.non_crown_participant? || org.current_non_crown_agreement?
  end

  def organisation_admin_or_super_admin?
    user.super_admin? || user.is_organisations_admin?(record.organisation)
  end

  def group_admin?
    record.memberships.find_by(user:)&.group_admin?
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      if user.super_admin?
        scope.all
      elsif user.organisation_admin?
        scope.where(organisation_id: user.organisation_id).or(scope.where(id: user.groups.select(:id)))
      else
        scope.for_user(user)
      end
    end
  end
end
