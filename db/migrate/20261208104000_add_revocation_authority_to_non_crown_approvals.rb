class AddRevocationAuthorityToNonCrownApprovals < ActiveRecord::Migration[8.1]
  # Existing revocations remain historical records. Do not invent decision
  # references for them; apply the complete-evidence rule to new changes.
  def up
    add_column :non_crown_organisation_approvals, :revocation_authority_reference, :string, limit: 500
    add_column :non_crown_organisation_approvals, :revocation_authorising_officer_name, :string, limit: 180
    add_column :non_crown_organisation_approvals, :revocation_decided_on, :date

    remove_check_constraint :non_crown_organisation_approvals,
      name: "non_crown_approvals_complete_revocation"

    add_check_constraint :non_crown_organisation_approvals,
      "(revoked_at IS NULL AND revoked_by_id IS NULL AND revocation_reason IS NULL AND revocation_authority_reference IS NULL AND revocation_authorising_officer_name IS NULL AND revocation_decided_on IS NULL) OR (revoked_at IS NOT NULL AND revoked_by_id IS NOT NULL AND revocation_reason IS NOT NULL AND length(trim(revocation_reason)) > 0 AND revocation_authority_reference IS NOT NULL AND length(trim(revocation_authority_reference)) >= 6 AND revocation_authorising_officer_name IS NOT NULL AND length(trim(revocation_authorising_officer_name)) > 0 AND revocation_decided_on IS NOT NULL)",
      name: "non_crown_approvals_complete_revocation",
      validate: false
  end

  def down
    if connection.select_value("SELECT 1 FROM non_crown_organisation_approvals WHERE revocation_authority_reference IS NOT NULL OR revocation_authorising_officer_name IS NOT NULL OR revocation_decided_on IS NOT NULL LIMIT 1")
      raise ActiveRecord::IrreversibleMigration,
        "Preserve institutional revocation decision records; use a forward correction."
    end

    remove_check_constraint :non_crown_organisation_approvals,
      name: "non_crown_approvals_complete_revocation"
    remove_column :non_crown_organisation_approvals, :revocation_decided_on
    remove_column :non_crown_organisation_approvals, :revocation_authorising_officer_name
    remove_column :non_crown_organisation_approvals, :revocation_authority_reference
    add_check_constraint :non_crown_organisation_approvals,
      "(revoked_at IS NULL AND revoked_by_id IS NULL AND revocation_reason IS NULL) OR (revoked_at IS NOT NULL AND revoked_by_id IS NOT NULL AND length(trim(revocation_reason)) > 0)",
      name: "non_crown_approvals_complete_revocation"
  end
end
