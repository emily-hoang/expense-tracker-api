class CreateImportRecords < ActiveRecord::Migration[7.0]
  def change
    create_table :import_records do |t|
      t.references :user, null: false, foreign_key: true
      t.string :filename
      t.string :status # pending, processing, completed, failed
      t.integer :total_rows
      t.integer :imported_count, default: 0
      t.integer :skipped_count, default: 0
      t.integer :failed_count, default: 0
      t.text :error_messages
      t.jsonb :import_summary # Store statistics
      t.datetime :started_at
      t.datetime :completed_at
      
      t.timestamps
    end
    
    add_index :import_records, :status
    add_index :import_records, [:user_id, :created_at]
  end
end
