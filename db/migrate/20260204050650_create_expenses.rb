class CreateExpenses < ActiveRecord::Migration[8.1]
  def change
    create_table :expenses do |t|
      t.references :user, null: false, foreign_key: true
      t.references :category, null: false, foreign_key: true
      t.decimal :amount
      t.text :description
      t.date :expense_date
      t.string :payment_method
      t.text :notes

      t.timestamps
    end
  end
end
