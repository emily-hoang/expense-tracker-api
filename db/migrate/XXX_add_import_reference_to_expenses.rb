class AddImportReferenceToExpenses < ActiveRecord::Migration[7.0]
  def change
    add_reference :expenses, :import_record, foreign_key: true
    add_column :expenses, :original_description, :text
    add_column :expenses, :merchant_name, :string
    add_column :expenses, :transaction_type, :string # expense, income, transfer
    
    add_index :expenses, :merchant_name
    add_index :expenses, :transaction_type
  end
end
