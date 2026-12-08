class EnsureFormsSupportEnquiryIntegrity < ActiveRecord::Migration[8.1]
  def up
    # The support_enquiries table and its indexes already exist in the
    # operative Forms Admin schema. Preserve existing records.
    add_check_constraint :support_enquiries,
      "status IN ('open', 'in_progress', 'answered', 'closed')",
      name: "forms_support_enquiries_valid_status"

    add_check_constraint :support_enquiries,
      "category IN ('using_forms', 'about_forms')",
      name: "forms_support_enquiries_valid_category"

    add_check_constraint :support_enquiries,
      "length(trim(coalesce(contact_email, ''))) > 0 OR length(trim(coalesce(discord_contact, ''))) > 0",
      name: "forms_support_enquiries_contact_required"
  end

  def down
    # Reversing validation constraints does not destroy case records.
    remove_check_constraint :support_enquiries, name: "forms_support_enquiries_contact_required"
    remove_check_constraint :support_enquiries, name: "forms_support_enquiries_valid_category"
    remove_check_constraint :support_enquiries, name: "forms_support_enquiries_valid_status"
  end
end
