class CreateOrganisationClassifications < ActiveRecord::Migration[8.1]
  def up
    create_table :organisation_classifications do |t|
      t.references :organisation, null: false, foreign_key: { on_delete: :restrict }, index: { unique: true }
      t.references :recorded_by, null: false, foreign_key: { to_table: :users, on_delete: :restrict }
      t.string :status, null: false, limit: 20
      t.string :authority_reference, null: false, limit: 500
      t.string :authorising_officer_name, null: false, limit: 180
      t.date :effective_on, null: false
      t.timestamps
    end

    add_check_constraint :organisation_classifications,
                         "status IN ('crown', 'non_crown')",
                         name: "organisation_classifications_valid_status"
    add_check_constraint :organisation_classifications,
                         "length(trim(authority_reference)) >= 6 AND length(trim(authorising_officer_name)) > 0",
                         name: "organisation_classifications_evidence_required"
    # Existing organisations remain unclassified until competent evidence is
    # recorded. Historical memorandum signatures are not proof of Crown status.
  end
  def down
    if connection.select_value("SELECT 1 FROM organisation_classifications LIMIT 1")
      raise ActiveRecord::IrreversibleMigration,
        "Verified institutional classifications are historical records. Preserve them and use a forward correction."
    end

    drop_table :organisation_classifications
  end
end
