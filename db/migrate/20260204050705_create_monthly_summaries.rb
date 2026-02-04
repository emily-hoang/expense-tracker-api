class CreateMonthlySummaries < ActiveRecord::Migration[8.1]
  def change
    create_table :monthly_summaries do |t|
      t.references :user, null: false, foreign_key: true
      t.references :category, null: false, foreign_key: true
      t.integer :year
      t.integer :month
      t.decimal :total_amount
      t.integer :expense_count
      t.decimal :budget_amount

      t.timestamps
    end
  end
end
