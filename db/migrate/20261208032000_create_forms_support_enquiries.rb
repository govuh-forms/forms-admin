class CreateFormsSupportEnquiries < ActiveRecord::Migration[8.1]
  def up
    create_table :support_enquiries do |t|
      t.string :reference, null: false, limit: 40
      t.string :category, null: false, limit: 45
      t.string :contact_name, null: false, limit: 150
      t.string :contact_email, limit: 254
      t.string :discord_contact, limit: 100
      t.text :message, null: false
      t.string :status, null: false, default: "open", limit: 30
      t.text :staff_reply
      t.datetime :replied_at
      t.string :access_token_digest, null: false, limit: 64
      t.string :handled_by, limit: 150
      t.timestamps
    end
    add_index :support_enquiries, :reference, unique: true
    add_index :support_enquiries, :access_token_digest, unique: true
    add_index :support_enquiries, [:status, :created_at]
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
    if connection.select_value("SELECT 1 FROM support_enquiries LIMIT 1")
      raise ActiveRecord::IrreversibleMigration,
        "Support cases and staff replies are institutional records. Preserve them and use a forward correction."
    end

    drop_table :support_enquiries
  end
end
