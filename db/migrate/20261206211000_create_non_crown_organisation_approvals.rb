class CreateNonCrownOrganisationApprovals < ActiveRecord::Migration[8.1]
  def up
    create_table :non_crown_organisation_approvals do |t|
      t.references :organisation, null: false, foreign_key: true
      t.references :recorded_by, null: false, foreign_key: { to_table: :users }
      t.references :revoked_by, null: true, foreign_key: { to_table: :users }
      t.string :authority_reference, null: false, limit: 500
      t.string :authorising_officer_name, null: false, limit: 180
      t.text :authority_scope, null: false
      t.date :approved_on, null: false
      t.datetime :revoked_at
      t.text :revocation_reason
      t.string :revocation_authority_reference, limit: 500
      t.string :revocation_authorising_officer_name, limit: 180
      t.date :revocation_decided_on
      t.timestamps
    end

    add_index :non_crown_organisation_approvals, :organisation_id,
      unique: true, where: "revoked_at IS NULL",
      name: "index_current_non_crown_approval_by_organisation"
    add_check_constraint :non_crown_organisation_approvals,
      "(revoked_at IS NULL AND revoked_by_id IS NULL AND revocation_reason IS NULL AND revocation_authority_reference IS NULL AND revocation_authorising_officer_name IS NULL AND revocation_decided_on IS NULL) OR (revoked_at IS NOT NULL AND revoked_by_id IS NOT NULL AND revocation_reason IS NOT NULL AND length(trim(revocation_reason)) > 0 AND revocation_authority_reference IS NOT NULL AND length(trim(revocation_authority_reference)) >= 6 AND revocation_authorising_officer_name IS NOT NULL AND length(trim(revocation_authorising_officer_name)) > 0 AND revocation_decided_on IS NOT NULL)",
      name: "non_crown_approvals_complete_revocation"
  end
  def down
    if connection.select_value("SELECT 1 FROM non_crown_organisation_approvals LIMIT 1")
      raise ActiveRecord::IrreversibleMigration,
        "Participation approvals are historical institutional records. Retain the table and use a forward correction."
    end

    drop_table :non_crown_organisation_approvals
  end
end
