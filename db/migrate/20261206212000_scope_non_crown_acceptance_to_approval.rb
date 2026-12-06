class ScopeNonCrownAcceptanceToApproval < ActiveRecord::Migration[8.1]
  def up
    add_reference :mou_signatures, :non_crown_organisation_approval,
      null: true, foreign_key: { on_delete: :restrict }

    remove_index :mou_signatures, name: "unique_current_form_agreement_per_organisation"

    add_index :mou_signatures,
      [:organisation_id, :accepted_document_version],
      unique: true, where: "accepted_document_version IS NOT NULL AND agreement_type = 'crown'",
      name: "unique_current_crown_agreement_per_organisation"

    add_index :mou_signatures,
      [:organisation_id, :accepted_document_version, :non_crown_organisation_approval_id],
      unique: true,
      where: "accepted_document_version IS NOT NULL AND agreement_type = 'non_crown' AND non_crown_organisation_approval_id IS NOT NULL",
      name: "unique_non_crown_acceptance_per_approval"
  end

  def down
    remove_index :mou_signatures, name: "unique_non_crown_acceptance_per_approval"
    remove_index :mou_signatures, name: "unique_current_crown_agreement_per_organisation"
    add_index :mou_signatures,
      [:organisation_id, :agreement_type, :accepted_document_version],
      unique: true, where: "accepted_document_version IS NOT NULL",
      name: "unique_current_form_agreement_per_organisation"
    remove_reference :mou_signatures, :non_crown_organisation_approval
  end
end
