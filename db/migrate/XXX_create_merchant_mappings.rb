class CreateMerchantMappings < ActiveRecord::Migration[7.0]
  def change
    create_table :merchant_mappings do |t|
      t.references :user, null: false, foreign_key: true
      t.string :merchant_pattern # Regex pattern for matching
      t.string :merchant_name
      t.references :category, foreign_key: true
      t.integer :usage_count, default: 0
      
      t.timestamps
    end
    
    add_index :merchant_mappings, [:user_id, :merchant_pattern], unique: true
  end
end
